// Guardian Firestore security rules tests (dev-only).
//
// Runs against the local Firestore emulator under a demo project ID, so it can
// never read or write a real Firebase project. See README.md.
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, it } from 'node:test';

import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  Timestamp,
  collection,
  collectionGroup,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  query,
  serverTimestamp,
  setDoc,
  updateDoc,
  deleteField,
  disableNetwork,
  enableNetwork,
  onSnapshot,
  where,
  writeBatch,
} from 'firebase/firestore';

const PROJECT_ID = 'demo-guardian-rules';

const ADMIN = 'admin';
const ALICE = 'alice'; // guardian
const BOB = 'bob'; // protected person
const EVE = 'eve'; // unrelated user

const PAST = Timestamp.fromDate(new Date('2026-01-01T00:00:00Z'));
const FUTURE = Timestamp.fromDate(new Date('2030-01-01T00:00:00Z'));

let env;

const email = (uid) => `${uid}@example.com`;
const db = (uid) => env.authenticatedContext(uid, { email: email(uid) }).firestore();
const anon = () => env.unauthenticatedContext().firestore();

const profile = (uid, role = 'user') => ({
  uid,
  name: uid[0].toUpperCase() + uid.slice(1),
  email: email(uid),
  role,
  createdAt: PAST,
  isOnline: false,
});

const relationship = (id, status, extra = {}) => ({
  id,
  guardianUid: ALICE,
  protectedPersonUid: BOB,
  status,
  role: 'child',
  initiatedBy: ALICE,
  createdAt: PAST,
  acceptedAt: status === 'accepted' ? PAST : null,
  updatedAt: PAST,
  ...extra,
});

/** A valid new invitation from ALICE to BOB, written with server time. */
const invitation = (id, overrides = {}) => ({
  id,
  guardianUid: ALICE,
  protectedPersonUid: BOB,
  status: 'pending',
  role: 'child',
  initiatedBy: ALICE,
  createdAt: serverTimestamp(),
  acceptedAt: null,
  updatedAt: serverTimestamp(),
  ...overrides,
});

const rel = (firestore, id) => doc(firestore, 'guardian_relationships', id);
const user = (firestore, uid) => doc(firestore, 'users', uid);

before(async () => {
  env = await initializeTestEnvironment({
    projectId: PROJECT_ID,
    firestore: {
      rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8'),
    },
  });
});

after(async () => {
  await env?.cleanup();
});

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (context) => {
    const f = context.firestore();
    await setDoc(user(f, ADMIN), profile(ADMIN, 'admin'));
    await setDoc(user(f, ALICE), profile(ALICE));
    await setDoc(user(f, BOB), profile(BOB));
    await setDoc(user(f, EVE), profile(EVE));
    // A profile from before this phase: no name, no isOnline, no role.
    await setDoc(user(f, 'legacy'), { uid: 'legacy', email: email('legacy'), createdAt: PAST });

    await setDoc(rel(f, 'pending1'), relationship('pending1', 'pending'));
    await setDoc(rel(f, 'accepted1'), relationship('accepted1', 'accepted'));
    await setDoc(rel(f, 'rejected1'), relationship('rejected1', 'rejected'));
    await setDoc(rel(f, 'cancelled1'), relationship('cancelled1', 'cancelled'));
    await setDoc(rel(f, 'removed1'), relationship('removed1', 'removed'));
    await setDoc(rel(f, 'withIdentity'), relationship('withIdentity', 'accepted', {
      guardianDisplayName: 'Alice',
      guardianEmail: email(ALICE),
      protectedPersonDisplayName: 'Bob',
    }));
    // A relationship from before this phase: device-clock times, no id, no
    // acceptedAt, no updatedAt.
    await setDoc(rel(f, 'legacyPending'), {
      guardianUid: ALICE,
      protectedPersonUid: BOB,
      status: 'pending',
      role: 'other',
      initiatedBy: ALICE,
      createdAt: PAST,
    });
  });
});

// ─────────────────────────────────────────────────────────────────────────────
describe('users: create', () => {
  const newProfile = (overrides = {}) => ({
    uid: 'carol',
    name: 'Carol',
    email: 'Carol@Example.com', // case may differ from the auth token
    role: 'user',
    createdAt: Timestamp.now(),
    isOnline: true,
    ...overrides,
  });
  const carol = () => db('carol');

  it('an ordinary user can create their own ordinary profile', async () => {
    await assertSucceeds(setDoc(user(carol(), 'carol'), newProfile()));
  });

  it('the registration write (set with merge) is allowed', async () => {
    await assertSucceeds(setDoc(user(carol(), 'carol'), newProfile(), { merge: true }));
  });

  it('cannot create themselves as admin', async () => {
    await assertFails(setDoc(user(carol(), 'carol'), newProfile({ role: 'admin' })));
  });

  it('cannot create a profile for someone else', async () => {
    await assertFails(setDoc(user(carol(), 'dave'), newProfile({ uid: 'dave' })));
  });

  it('uid field must match the document', async () => {
    await assertFails(setDoc(user(carol(), 'carol'), newProfile({ uid: 'dave' })));
  });

  it('email must be the signed-in account\'s own email', async () => {
    await assertFails(setDoc(user(carol(), 'carol'), newProfile({ email: email(BOB) })));
  });

  it('cannot add fields AppUser does not have', async () => {
    await assertFails(setDoc(user(carol(), 'carol'), { ...newProfile(), isAdmin: true }));
  });

  it('signed-out callers cannot create profiles', async () => {
    await assertFails(setDoc(user(anon(), 'carol'), newProfile()));
  });
});

describe('users: update', () => {
  it('cannot self-promote to admin', async () => {
    await assertFails(updateDoc(user(db(ALICE), ALICE), { role: 'admin' }));
  });

  it('cannot self-promote with a full-document rewrite either', async () => {
    await assertFails(setDoc(user(db(ALICE), ALICE), profile(ALICE, 'admin')));
  });

  it('cannot change an existing admin\'s role (not their document)', async () => {
    await assertFails(updateDoc(user(db(ALICE), ADMIN), { role: 'user' }));
  });

  it('cannot change another user\'s role or any of their fields', async () => {
    await assertFails(updateDoc(user(db(ALICE), BOB), { role: 'admin' }));
    await assertFails(updateDoc(user(db(ALICE), BOB), { isOnline: true }));
  });

  it('even an admin cannot change a role through the client', async () => {
    await assertFails(updateDoc(user(db(ADMIN), ADMIN), { role: 'user' }));
    await assertFails(updateDoc(user(db(ADMIN), BOB), { role: 'admin' }));
  });

  it('can update isOnline (sign-in / logout)', async () => {
    await assertSucceeds(updateDoc(user(db(ALICE), ALICE), { isOnline: true }));
    await assertSucceeds(updateDoc(user(db(ALICE), ALICE), { isOnline: false }));
  });

  it('can update their name', async () => {
    await assertSucceeds(updateDoc(user(db(ALICE), ALICE), { name: 'Alice M.' }));
  });

  it('can update email only to their own account email', async () => {
    await assertSucceeds(updateDoc(user(db(ALICE), ALICE), { email: 'ALICE@example.com' }));
    await assertFails(updateDoc(user(db(ALICE), ALICE), { email: email(BOB) }));
  });

  it('uid and createdAt are immutable', async () => {
    await assertFails(updateDoc(user(db(ALICE), ALICE), { uid: BOB }));
    await assertFails(updateDoc(user(db(ALICE), ALICE), { createdAt: FUTURE }));
  });

  it('wrong types are rejected', async () => {
    await assertFails(updateDoc(user(db(ALICE), ALICE), { isOnline: 'yes' }));
    await assertFails(updateDoc(user(db(ALICE), ALICE), { name: 42 }));
  });

  it('legacy profile: the isOnline-only update works; a full rewrite that '
    + 'adds a role does not', async () => {
    await assertSucceeds(updateDoc(user(db('legacy'), 'legacy'), { isOnline: true }));
    await assertFails(setDoc(user(db('legacy'), 'legacy'), profile('legacy'), { merge: true }));
  });

  it('profiles cannot be deleted by clients', async () => {
    await assertFails(deleteDoc(user(db(ALICE), ALICE)));
  });
});

describe('users: read', () => {
  it('a user can read their own profile', async () => {
    await assertSucceeds(getDoc(user(db(ALICE), ALICE)));
  });

  it('a user cannot read another user\'s profile (even a relationship participant)', async () => {
    await assertFails(getDoc(user(db(ALICE), BOB)));
    await assertFails(getDoc(user(db(BOB), ALICE)));
    await assertFails(getDoc(user(db(EVE), ALICE)));
  });

  it('a user cannot list profiles or look someone up by email', async () => {
    await assertFails(getDocs(collection(db(EVE), 'users')));
    await assertFails(getDocs(query(collection(db(EVE), 'users'), where('email', '==', email(BOB)))));
  });

  it('signed-out callers cannot read profiles', async () => {
    await assertFails(getDoc(user(anon(), ALICE)));
  });

  it('admin (retained): can read and list profiles, including email lookup', async () => {
    await assertSucceeds(getDoc(user(db(ADMIN), BOB)));
    await assertSucceeds(getDocs(query(collection(db(ADMIN), 'users'), where('email', '==', email(BOB)))));
  });
});

// ─────────────────────────────────────────────────────────────────────────────
describe('relationships: read', () => {
  it('the guardian can read their relationship', async () => {
    await assertSucceeds(getDoc(rel(db(ALICE), 'accepted1')));
  });

  it('the protected person can read their relationship', async () => {
    await assertSucceeds(getDoc(rel(db(BOB), 'accepted1')));
  });

  it('an unrelated user cannot read it, directly or by query', async () => {
    await assertFails(getDoc(rel(db(EVE), 'accepted1')));
    await assertFails(getDocs(query(
      collection(db(EVE), 'guardian_relationships'),
      where('guardianUid', '==', ALICE),
    )));
  });

  it('the app\'s own queries are allowed', async () => {
    await assertSucceeds(getDocs(query(
      collection(db(ALICE), 'guardian_relationships'),
      where('guardianUid', '==', ALICE),
      where('status', '==', 'accepted'),
    )));
    await assertSucceeds(getDocs(query(
      collection(db(BOB), 'guardian_relationships'),
      where('protectedPersonUid', '==', BOB),
      where('status', '==', 'pending'),
    )));
  });

  it('signed-out callers cannot read relationships', async () => {
    await assertFails(getDoc(rel(anon(), 'accepted1')));
  });
});

describe('relationships: create', () => {
  it('a guardian can create a pending invitation stamped with server time', async () => {
    await assertSucceeds(setDoc(rel(db(ALICE), 'new1'), invitation('new1')));
  });

  it('the invitation may omit acceptedAt and id', async () => {
    const { acceptedAt, id, ...rest } = invitation('new1');
    await assertSucceeds(setDoc(rel(db(ALICE), 'new1'), rest));
  });

  it('cannot create an already-accepted relationship', async () => {
    await assertFails(setDoc(rel(db(ALICE), 'new1'),
      invitation('new1', { status: 'accepted', acceptedAt: serverTimestamp() })));
    await assertFails(setDoc(rel(db(ALICE), 'new1'), invitation('new1', { status: 'accepted' })));
  });

  it('cannot forge acceptedAt', async () => {
    await assertFails(setDoc(rel(db(ALICE), 'new1'), invitation('new1', { acceptedAt: PAST })));
    await assertFails(setDoc(rel(db(ALICE), 'new1'),
      invitation('new1', { acceptedAt: serverTimestamp() })));
  });

  it('cannot forge createdAt or updatedAt', async () => {
    await assertFails(setDoc(rel(db(ALICE), 'new1'), invitation('new1', { createdAt: PAST })));
    await assertFails(setDoc(rel(db(ALICE), 'new1'), invitation('new1', { createdAt: FUTURE })));
    await assertFails(setDoc(rel(db(ALICE), 'new1'), invitation('new1', { updatedAt: PAST })));
  });

  it('initiatedBy must be the creator', async () => {
    await assertFails(setDoc(rel(db(ALICE), 'new1'), invitation('new1', { initiatedBy: BOB })));
  });

  it('the creator must be the guardian (the supported direction)', async () => {
    // Bob cannot create a relationship naming Alice as his guardian, even as
    // the initiator.
    await assertFails(setDoc(rel(db(BOB), 'new1'),
      invitation('new1', { initiatedBy: BOB })));
    await assertFails(setDoc(rel(db(BOB), 'new1'), invitation('new1', {
      guardianUid: BOB, protectedPersonUid: ALICE, initiatedBy: BOB, status: 'accepted',
    })));
  });

  it('cannot choose someone else\'s identity fields', async () => {
    // Eve cannot create a relationship between Alice and Bob.
    await assertFails(setDoc(rel(db(EVE), 'new1'), invitation('new1')));
    await assertFails(setDoc(rel(db(EVE), 'new1'), invitation('new1', { initiatedBy: EVE })));
    // Alice cannot invite herself.
    await assertFails(setDoc(rel(db(ALICE), 'new1'),
      invitation('new1', { protectedPersonUid: ALICE })));
    await assertFails(setDoc(rel(db(ALICE), 'new1'),
      invitation('new1', { protectedPersonUid: '' })));
  });

  it('rejects unexpected fields, unknown roles and a mismatched id', async () => {
    // (Phase 11 allows the guardian's own identity on creation, so the
    // unexpected-field example is one that is still not in the schema.)
    await assertFails(setDoc(rel(db(ALICE), 'new1'),
      { ...invitation('new1'), protectedPersonEmail: email(BOB) }));
    await assertFails(setDoc(rel(db(ALICE), 'new1'), invitation('new1', { role: 'owner' })));
    await assertFails(setDoc(rel(db(ALICE), 'new1'), invitation('other-id')));
  });

  it('required fields must be present', async () => {
    const { protectedPersonUid, ...missing } = invitation('new1');
    await assertFails(setDoc(rel(db(ALICE), 'new1'), missing));
  });

  it('signed-out callers cannot create relationships', async () => {
    await assertFails(setDoc(rel(anon(), 'new1'), invitation('new1')));
  });

  it('admin (Phase 14A): cannot create relationships for others, accepted or pending', async () => {
    await assertFails(setDoc(rel(db(ADMIN), 'new1'), relationship('new1', 'accepted')));
    await assertFails(setDoc(rel(db(ADMIN), 'new1'), invitation('new1')));
    await assertFails(setDoc(rel(db(ADMIN), 'new1'), relationship('new1', 'accepted', {
      guardianUid: ADMIN, initiatedBy: ADMIN,
    })));
  });

  it('admin (Phase 14A): can still invite as an ordinary guardian', async () => {
    await assertSucceeds(setDoc(rel(db(ADMIN), 'new1'),
      invitation('new1', { guardianUid: ADMIN, initiatedBy: ADMIN })));
  });
});

describe('relationships: status transitions', () => {
  const accept = { status: 'accepted', acceptedAt: serverTimestamp(), updatedAt: serverTimestamp() };
  const to = (status) => ({ status, updatedAt: serverTimestamp() });

  it('the guardian cannot accept their own pending invitation', async () => {
    await assertFails(updateDoc(rel(db(ALICE), 'pending1'), accept));
  });

  it('the protected person can accept, with server-time acceptedAt', async () => {
    await assertSucceeds(updateDoc(rel(db(BOB), 'pending1'), accept));
  });

  it('acceptedAt cannot be client-forged, or left out', async () => {
    await assertFails(updateDoc(rel(db(BOB), 'pending1'), { ...accept, acceptedAt: PAST }));
    await assertFails(updateDoc(rel(db(BOB), 'pending1'), { ...accept, acceptedAt: FUTURE }));
    await assertFails(updateDoc(rel(db(BOB), 'pending1'), to('accepted')));
  });

  it('updatedAt must be server time', async () => {
    await assertFails(updateDoc(rel(db(BOB), 'pending1'), { status: 'rejected', updatedAt: PAST }));
    await assertFails(updateDoc(rel(db(BOB), 'pending1'), { status: 'rejected' }));
  });

  it('the protected person can reject; the guardian cannot', async () => {
    await assertFails(updateDoc(rel(db(ALICE), 'pending1'), to('rejected')));
    await assertSucceeds(updateDoc(rel(db(BOB), 'pending1'), to('rejected')));
  });

  it('the guardian can cancel; the protected person cannot', async () => {
    await assertFails(updateDoc(rel(db(BOB), 'pending1'), to('cancelled')));
    await assertSucceeds(updateDoc(rel(db(ALICE), 'pending1'), to('cancelled')));
  });

  it('either participant can remove an accepted relationship', async () => {
    await assertSucceeds(updateDoc(rel(db(ALICE), 'accepted1'), to('removed')));
  });

  it('the protected person can remove an accepted relationship', async () => {
    await assertSucceeds(updateDoc(rel(db(BOB), 'accepted1'), to('removed')));
  });

  it('an unrelated user cannot change status', async () => {
    await assertFails(updateDoc(rel(db(EVE), 'accepted1'), to('removed')));
    await assertFails(updateDoc(rel(db(EVE), 'pending1'), accept));
  });

  it('closed relationships cannot be reopened or re-accepted', async () => {
    for (const id of ['rejected1', 'cancelled1', 'removed1']) {
      await assertFails(updateDoc(rel(db(BOB), id), accept));
      await assertFails(updateDoc(rel(db(ALICE), id), to('pending')));
    }
  });

  it('other transitions are refused', async () => {
    await assertFails(updateDoc(rel(db(BOB), 'accepted1'), to('pending')));
    await assertFails(updateDoc(rel(db(ALICE), 'accepted1'), to('cancelled')));
    await assertFails(updateDoc(rel(db(BOB), 'accepted1'), to('rejected')));
    await assertFails(updateDoc(rel(db(ALICE), 'pending1'), to('removed')));
    await assertFails(updateDoc(rel(db(BOB), 'accepted1'), accept)); // re-accept
  });

  it('a no-op or non-status update is refused', async () => {
    await assertFails(updateDoc(rel(db(ALICE), 'accepted1'), { updatedAt: serverTimestamp() }));
    await assertFails(updateDoc(rel(db(ALICE), 'accepted1'), { role: 'parent', updatedAt: serverTimestamp() }));
  });

  it('legacy relationship (no id, acceptedAt or updatedAt) can still be accepted', async () => {
    await assertSucceeds(updateDoc(rel(db(BOB), 'legacyPending'), accept));
  });
});

describe('relationships: immutable identity and consent fields', () => {
  const accept = { status: 'accepted', acceptedAt: serverTimestamp(), updatedAt: serverTimestamp() };
  const cancel = { status: 'cancelled', updatedAt: serverTimestamp() };
  const remove = { status: 'removed', updatedAt: serverTimestamp() };

  it('guardianUid is immutable', async () => {
    await assertFails(updateDoc(rel(db(BOB), 'pending1'), { ...accept, guardianUid: EVE }));
    await assertFails(updateDoc(rel(db(ALICE), 'accepted1'), { ...remove, guardianUid: EVE }));
  });

  it('protectedPersonUid is immutable', async () => {
    await assertFails(updateDoc(rel(db(ALICE), 'pending1'), { ...cancel, protectedPersonUid: EVE }));
    await assertFails(updateDoc(rel(db(BOB), 'accepted1'), { ...remove, protectedPersonUid: EVE }));
  });

  it('participants cannot swap roles', async () => {
    await assertFails(updateDoc(rel(db(BOB), 'pending1'),
      { ...accept, guardianUid: BOB, protectedPersonUid: ALICE }));
  });

  it('initiatedBy is immutable', async () => {
    await assertFails(updateDoc(rel(db(BOB), 'pending1'), { ...accept, initiatedBy: BOB }));
  });

  it('createdAt is immutable', async () => {
    await assertFails(updateDoc(rel(db(BOB), 'pending1'), { ...accept, createdAt: FUTURE }));
    await assertFails(updateDoc(rel(db(BOB), 'pending1'), { ...accept, createdAt: serverTimestamp() }));
  });

  it('relationship role is immutable for participants', async () => {
    await assertFails(updateDoc(rel(db(BOB), 'pending1'), { ...accept, role: 'friend' }));
  });

  it('acceptedAt cannot be rewritten after acceptance', async () => {
    await assertFails(updateDoc(rel(db(ALICE), 'accepted1'), { ...remove, acceptedAt: FUTURE }));
  });

  it('participants cannot add fields during a transition', async () => {
    await assertFails(updateDoc(rel(db(BOB), 'pending1'), { ...accept, protectedPersonDisplayName: 'Bob' }));
  });

  it('admin (Phase 14A): cannot update any field', async () => {
    await assertFails(updateDoc(rel(db(ADMIN), 'accepted1'), { role: 'parent', status: 'pending' }));
    await assertFails(updateDoc(rel(db(ADMIN), 'accepted1'), { role: 'parent' }));
    await assertFails(updateDoc(rel(db(ADMIN), 'accepted1'), { updatedAt: serverTimestamp() }));
  });
});

describe('relationships: delete (Phase 14A: never by clients)', () => {
  for (const id of ['pending1', 'accepted1', 'rejected1', 'cancelled1', 'removed1']) {
    it(`nobody can delete a ${id.replace('1', '')} relationship`, async () => {
      await assertFails(deleteDoc(rel(db(ALICE), id)));
      await assertFails(deleteDoc(rel(db(BOB), id)));
      await assertFails(deleteDoc(rel(db(EVE), id)));
      await assertFails(deleteDoc(rel(db(ADMIN), id)));
      await assertFails(deleteDoc(rel(anon(), id)));
    });
  }
});

describe('admin status cannot be faked', () => {
  it('a user without a profile is not an admin', async () => {
    const ghost = db('ghost');
    await assertFails(setDoc(rel(ghost, 'new1'), relationship('new1', 'accepted', {
      guardianUid: 'ghost', initiatedBy: 'ghost',
    })));
  });

  it('a user who tried to self-promote is still not an admin', async () => {
    await assertFails(updateDoc(user(db(EVE), EVE), { role: 'admin' }));
    await assertFails(getDocs(collection(db(EVE), 'users')));
    await assertFails(setDoc(rel(db(EVE), 'new1'), relationship('new1', 'accepted')));
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// Phase 11: family identity projection on the relationship document.
describe('identity: on creation', () => {
  it('the guardian can include their own display name and email', async () => {
    await assertSucceeds(setDoc(rel(db(ALICE), 'new1'), invitation('new1', {
      guardianDisplayName: 'Alice', guardianEmail: 'Alice@Example.com',
    })));
  });

  it('guardianEmail must be the guardian\'s own account email', async () => {
    await assertFails(setDoc(rel(db(ALICE), 'new1'),
      invitation('new1', { guardianDisplayName: 'Alice', guardianEmail: email(BOB) })));
  });

  it('guardianDisplayName must be a non-empty, reasonable string', async () => {
    await assertFails(setDoc(rel(db(ALICE), 'new1'), invitation('new1', { guardianDisplayName: '' })));
    await assertFails(setDoc(rel(db(ALICE), 'new1'), invitation('new1', { guardianDisplayName: 42 })));
    await assertFails(setDoc(rel(db(ALICE), 'new1'),
      invitation('new1', { guardianDisplayName: 'x'.repeat(201) })));
  });

  it('the guardian cannot set the protected person\'s identity', async () => {
    await assertFails(setDoc(rel(db(ALICE), 'new1'),
      invitation('new1', { protectedPersonDisplayName: 'Bob' })));
    // Explicit null (unknown) is fine.
    await assertSucceeds(setDoc(rel(db(ALICE), 'new1'),
      invitation('new1', { protectedPersonDisplayName: null })));
  });

  it('there is no protected-person email field', async () => {
    await assertFails(setDoc(rel(db(ALICE), 'new1'),
      invitation('new1', { protectedPersonEmail: email(BOB) })));
  });
});

describe('identity: participant-owned updates', () => {
  const guardianIdentity = (fields) => ({ ...fields, updatedAt: serverTimestamp() });
  const ppIdentity = (fields) => ({ ...fields, updatedAt: serverTimestamp() });

  it('the guardian can update their own identity (accepted and pending)', async () => {
    await assertSucceeds(updateDoc(rel(db(ALICE), 'accepted1'),
      guardianIdentity({ guardianDisplayName: 'Alice', guardianEmail: email(ALICE) })));
    await assertSucceeds(updateDoc(rel(db(ALICE), 'pending1'),
      guardianIdentity({ guardianDisplayName: 'Alice' })));
  });

  it('guardianEmail can only be the guardian\'s own account email', async () => {
    await assertFails(updateDoc(rel(db(ALICE), 'accepted1'),
      guardianIdentity({ guardianEmail: email(EVE) })));
  });

  it('the guardian cannot update protectedPersonDisplayName', async () => {
    await assertFails(updateDoc(rel(db(ALICE), 'accepted1'),
      ppIdentity({ protectedPersonDisplayName: 'Not Bob' })));
    await assertFails(updateDoc(rel(db(ALICE), 'withIdentity'),
      ppIdentity({ protectedPersonDisplayName: 'Not Bob' })));
  });

  it('the protected person can update their own display name', async () => {
    await assertSucceeds(updateDoc(rel(db(BOB), 'accepted1'),
      ppIdentity({ protectedPersonDisplayName: 'Bob' })));
    await assertSucceeds(updateDoc(rel(db(BOB), 'pending1'),
      ppIdentity({ protectedPersonDisplayName: 'Bob' })));
  });

  it('the protected person cannot update guardianDisplayName or guardianEmail', async () => {
    await assertFails(updateDoc(rel(db(BOB), 'withIdentity'),
      guardianIdentity({ guardianDisplayName: 'Mallory' })));
    await assertFails(updateDoc(rel(db(BOB), 'withIdentity'),
      guardianIdentity({ guardianEmail: email(BOB) })));
  });

  it('an identity update cannot change status', async () => {
    await assertFails(updateDoc(rel(db(ALICE), 'accepted1'),
      guardianIdentity({ guardianDisplayName: 'Alice', status: 'removed' })));
    await assertFails(updateDoc(rel(db(BOB), 'pending1'), {
      protectedPersonDisplayName: 'Bob', status: 'accepted',
      acceptedAt: serverTimestamp(), updatedAt: serverTimestamp(),
    }));
  });

  it('an identity update cannot change acceptedAt', async () => {
    await assertFails(updateDoc(rel(db(BOB), 'accepted1'),
      ppIdentity({ protectedPersonDisplayName: 'Bob', acceptedAt: serverTimestamp() })));
  });

  it('an identity update cannot change role', async () => {
    await assertFails(updateDoc(rel(db(ALICE), 'accepted1'),
      guardianIdentity({ guardianDisplayName: 'Alice', role: 'parent' })));
  });

  it('an identity update cannot change either uid', async () => {
    await assertFails(updateDoc(rel(db(ALICE), 'accepted1'),
      guardianIdentity({ guardianDisplayName: 'Alice', guardianUid: EVE })));
    await assertFails(updateDoc(rel(db(BOB), 'accepted1'),
      ppIdentity({ protectedPersonDisplayName: 'Bob', protectedPersonUid: EVE })));
  });

  it('an identity update cannot change initiatedBy', async () => {
    await assertFails(updateDoc(rel(db(BOB), 'accepted1'),
      ppIdentity({ protectedPersonDisplayName: 'Bob', initiatedBy: BOB })));
  });

  it('an identity update cannot change createdAt', async () => {
    await assertFails(updateDoc(rel(db(ALICE), 'accepted1'),
      guardianIdentity({ guardianDisplayName: 'Alice', createdAt: serverTimestamp() })));
  });

  it('an identity update cannot add arbitrary fields', async () => {
    await assertFails(updateDoc(rel(db(ALICE), 'accepted1'),
      guardianIdentity({ guardianDisplayName: 'Alice', isOnline: true })));
    await assertFails(updateDoc(rel(db(BOB), 'accepted1'),
      ppIdentity({ protectedPersonDisplayName: 'Bob', protectedPersonEmail: email(BOB) })));
  });

  it('an identity update must use the server\'s updatedAt', async () => {
    await assertFails(updateDoc(rel(db(BOB), 'accepted1'),
      { protectedPersonDisplayName: 'Bob', updatedAt: PAST }));
    await assertFails(updateDoc(rel(db(BOB), 'accepted1'), { protectedPersonDisplayName: 'Bob' }));
  });

  it('an identity update must change an identity value', async () => {
    await assertFails(updateDoc(rel(db(BOB), 'withIdentity'),
      ppIdentity({ protectedPersonDisplayName: 'Bob' })));
  });

  it('display names must be non-empty, reasonable strings', async () => {
    await assertFails(updateDoc(rel(db(BOB), 'accepted1'),
      ppIdentity({ protectedPersonDisplayName: '' })));
    await assertFails(updateDoc(rel(db(ALICE), 'accepted1'),
      guardianIdentity({ guardianDisplayName: 'x'.repeat(201) })));
  });

  it('closed relationships cannot have identity updated', async () => {
    for (const id of ['rejected1', 'cancelled1', 'removed1']) {
      await assertFails(updateDoc(rel(db(BOB), id), ppIdentity({ protectedPersonDisplayName: 'Bob' })));
      await assertFails(updateDoc(rel(db(ALICE), id), guardianIdentity({ guardianDisplayName: 'Alice' })));
    }
  });

  it('an unrelated user cannot update or read relationship identity', async () => {
    await assertFails(updateDoc(rel(db(EVE), 'accepted1'), ppIdentity({ protectedPersonDisplayName: 'Eve' })));
    await assertFails(updateDoc(rel(db(EVE), 'accepted1'), guardianIdentity({ guardianDisplayName: 'Eve' })));
    await assertFails(getDoc(rel(db(EVE), 'withIdentity')));
  });

  it('both participants can read the identity projection', async () => {
    await assertSucceeds(getDoc(rel(db(ALICE), 'withIdentity')));
    await assertSucceeds(getDoc(rel(db(BOB), 'withIdentity')));
  });

  it('identity does not unlock profiles: participants still cannot read each other', async () => {
    await assertFails(getDoc(user(db(BOB), ALICE)));
    await assertFails(getDoc(user(db(ALICE), BOB)));
  });

  it('Phase 10 transitions still work on a relationship carrying identity', async () => {
    await assertSucceeds(updateDoc(rel(db(BOB), 'withIdentity'),
      { status: 'removed', updatedAt: serverTimestamp() }));
  });

  it('admin (Phase 14A): cannot update identity fields', async () => {
    await assertFails(updateDoc(rel(db(ADMIN), 'accepted1'),
      { guardianDisplayName: 'Alice', protectedPersonDisplayName: 'Bob' }));
    await assertFails(updateDoc(rel(db(ADMIN), 'accepted1'),
      { guardianDisplayName: 'Mallory', updatedAt: serverTimestamp() }));
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// Phase 12: invitations by code.
//
// A guardian creates a pending, unbound relationship plus invitations/{H}
// where H = sha256(code). Redeeming = one batch that claims the invitation,
// binds the relationship to the redeemer and takes the pair lock.
const sha256 = (text) => createHash('sha256').update(text).digest('hex');
const CODE = 'K7Q2M9XW4DPV8RTZ3HNB';
const H = sha256(CODE);
const inv = (firestore, id) => doc(firestore, 'invitations', id);
const pair = (firestore, g, p) => doc(firestore, 'guardian_pairs', `${g}_${p}`);
const DAY = 24 * 60 * 60 * 1000;

/** The guardian's creation batch. */
function createInvite(firestore, relId, invitationId, { rel = {}, invite = {} } = {}) {
  const batch = writeBatch(firestore);
  batch.set(rel_(firestore, relId), {
    id: relId,
    guardianUid: ALICE,
    protectedPersonUid: '',
    status: 'pending',
    role: 'child',
    initiatedBy: ALICE,
    createdAt: serverTimestamp(),
    acceptedAt: null,
    updatedAt: serverTimestamp(),
    invitationId,
    guardianDisplayName: 'Alice',
    guardianEmail: email(ALICE),
    ...rel,
  });
  batch.set(inv(firestore, invitationId), {
    relationshipId: relId,
    guardianUid: ALICE,
    createdAt: serverTimestamp(),
    claimedBy: null,
    claimedAt: null,
    ...invite,
  });
  return batch.commit();
}

/** The redeemer's claim batch. */
function redeem(firestore, uid, relId, invitationId, { rel = {}, invite = {}, lock = true, lockFor } = {}) {
  const batch = writeBatch(firestore);
  batch.update(inv(firestore, invitationId), { claimedBy: uid, claimedAt: serverTimestamp(), ...invite });
  batch.update(rel_(firestore, relId), { protectedPersonUid: uid, updatedAt: serverTimestamp(), ...rel });
  if (lock) batch.set(pair(firestore, ALICE, uid), { relationshipId: lockFor ?? relId });
  return batch.commit();
}

const rel_ = (firestore, id) => doc(firestore, 'guardian_relationships', id);

/** Seeds an invitation directly (rules off), e.g. to back-date it. */
async function seedInvite(relId, invitationId, { createdAt = Timestamp.now(), claimedBy = null, protectedPersonUid = '', status = 'pending' } = {}) {
  await env.withSecurityRulesDisabled(async (context) => {
    const f = context.firestore();
    await setDoc(rel_(f, relId), {
      id: relId, guardianUid: ALICE, protectedPersonUid, status, role: 'child',
      initiatedBy: ALICE, createdAt, acceptedAt: null, updatedAt: createdAt,
      invitationId, guardianDisplayName: 'Alice', guardianEmail: email(ALICE),
    });
    await setDoc(inv(f, invitationId), { relationshipId: relId, guardianUid: ALICE, createdAt, claimedBy, claimedAt: null });
  });
}

describe('invitations: creation', () => {
  it('a guardian can create a code invitation (relationship + invitation)', async () => {
    await assertSucceeds(createInvite(db(ALICE), 'codeRel', H));
  });

  it('the relationship starts pending and unbound, with the guardian\'s own identity', async () => {
    await createInvite(db(ALICE), 'codeRel', H);
    const snap = await getDoc(rel_(db(ALICE), 'codeRel'));
    const data = snap.data();
    assert.equal(data.status, 'pending');
    assert.equal(data.protectedPersonUid, '');
    assert.equal(data.guardianDisplayName, 'Alice');
    assert.equal(data.protectedPersonDisplayName, undefined);
  });

  it('neither document can be created on its own', async () => {
    const alice = db(ALICE);
    const relOnly = writeBatch(alice);
    relOnly.set(rel_(alice, 'codeRel'), {
      id: 'codeRel', guardianUid: ALICE, protectedPersonUid: '', status: 'pending', role: 'child',
      initiatedBy: ALICE, createdAt: serverTimestamp(), updatedAt: serverTimestamp(), invitationId: H,
    });
    await assertFails(relOnly.commit());
    await assertFails(setDoc(inv(alice, H), {
      relationshipId: 'codeRel', guardianUid: ALICE, createdAt: serverTimestamp(), claimedBy: null, claimedAt: null,
    }));
  });

  it('the two documents must point at each other', async () => {
    await assertFails(createInvite(db(ALICE), 'codeRel', H, { invite: { relationshipId: 'other' } }));
    await assertFails(createInvite(db(ALICE), 'codeRel', H, { rel: { invitationId: sha256('other') } }));
  });

  it('the invitation id must be a SHA-256 digest (no short or predictable ids)', async () => {
    for (const weak of ['abc', ALICE, 'codeRel', '1234', 'A'.repeat(64)]) {
      await assertFails(createInvite(db(ALICE), 'codeRel', weak, { rel: { invitationId: weak } }));
    }
  });

  it('timestamps are server-controlled and nothing is pre-claimed', async () => {
    await assertFails(createInvite(db(ALICE), 'codeRel', H, { invite: { createdAt: PAST } }));
    await assertFails(createInvite(db(ALICE), 'codeRel', H, { rel: { createdAt: PAST } }));
    await assertFails(createInvite(db(ALICE), 'codeRel', H, { invite: { claimedBy: BOB } }));
    await assertFails(createInvite(db(ALICE), 'codeRel', H, { invite: { claimedAt: serverTimestamp() } }));
  });

  it('cannot start accepted, bound to someone, or carry their identity', async () => {
    await assertFails(createInvite(db(ALICE), 'codeRel', H,
      { rel: { status: 'accepted', acceptedAt: serverTimestamp() } }));
    await assertFails(createInvite(db(ALICE), 'codeRel', H, { rel: { protectedPersonUid: BOB } }));
    await assertFails(createInvite(db(ALICE), 'codeRel', H, { rel: { protectedPersonDisplayName: 'Bob' } }));
    await assertFails(createInvite(db(ALICE), 'codeRel', H, { rel: { protectedPersonEmail: email(BOB) } }));
  });

  it('the invitation document holds no identity or extra data', async () => {
    await assertFails(createInvite(db(ALICE), 'codeRel', H, { invite: { guardianDisplayName: 'Alice' } }));
    await assertFails(createInvite(db(ALICE), 'codeRel', H, { invite: { code: CODE } }));
    // guardianUid must be the creating guardian.
    await assertFails(createInvite(db(ALICE), 'codeRel', H, { invite: { guardianUid: BOB } }));
  });

  it('only the guardian themselves can create it', async () => {
    await assertFails(createInvite(db(EVE), 'codeRel', H));
    await assertFails(createInvite(db(ALICE), 'codeRel', H, { rel: { guardianEmail: email(BOB) } }));
  });

  it('a bound invitation cannot carry an invitation id', async () => {
    await assertFails(setDoc(rel_(db(ALICE), 'new1'), invitation('new1', { invitationId: H })));
  });
});

describe('invitations: lookup and enumeration', () => {
  beforeEach(async () => { await createInvite(db(ALICE), 'codeRel', H); });

  it('a holder of the code can fetch the invitation while it is redeemable', async () => {
    await assertSucceeds(getDoc(inv(db(BOB), H)));
  });

  it('invitations can never be listed or queried, even by their guardian', async () => {
    await assertFails(getDocs(collection(db(EVE), 'invitations')));
    await assertFails(getDocs(collection(db(ALICE), 'invitations')));
    await assertFails(getDocs(query(collection(db(EVE), 'invitations'), where('relationshipId', '==', 'codeRel'))));
  });

  it('an unknown code is refused, exactly like an unusable one', async () => {
    await assertFails(getDoc(inv(db(BOB), sha256('WRONG-CODE'))));
  });

  it('signed-out callers cannot fetch invitations', async () => {
    await assertFails(getDoc(inv(anon(), H)));
  });

  it('the guardian cannot redeem their own invitation', async () => {
    await assertFails(redeem(db(ALICE), ALICE, 'codeRel', H));
  });

  it('a holder of the code still cannot read the relationship before redeeming', async () => {
    await assertFails(getDoc(rel_(db(BOB), 'codeRel')));
    await assertFails(getDoc(rel_(db(EVE), 'codeRel')));
  });

  it('the code cannot be used to read any other relationship', async () => {
    await assertFails(getDoc(rel_(db(EVE), 'accepted1')));
  });
});

describe('invitations: redemption (claim)', () => {
  beforeEach(async () => { await createInvite(db(ALICE), 'codeRel', H); });

  it('a valid code binds the redeemer as the protected person, still pending', async () => {
    await assertSucceeds(redeem(db(BOB), BOB, 'codeRel', H));
    const data = (await getDoc(rel_(db(BOB), 'codeRel'))).data();
    assert.equal(data.protectedPersonUid, BOB);
    assert.equal(data.status, 'pending');
    assert.equal(data.guardianUid, ALICE);
    assert.equal(data.guardianDisplayName, 'Alice', 'the guardian identity is now visible to them');
    assert.equal(data.protectedPersonDisplayName, undefined, 'nothing about them is shared yet');
  });

  it('single use: nobody else can redeem it afterwards, or even fetch it', async () => {
    await redeem(db(BOB), BOB, 'codeRel', H);
    await assertFails(redeem(db(EVE), EVE, 'codeRel', H));
    await assertFails(getDoc(inv(db(EVE), H)));
    // The redeemer can still see their own invitation.
    await assertSucceeds(getDoc(inv(db(BOB), H)));
  });

  it('the redeemer cannot claim it twice', async () => {
    await redeem(db(BOB), BOB, 'codeRel', H);
    await assertFails(redeem(db(BOB), BOB, 'codeRel', H));
  });

  it('every part of the claim batch is required', async () => {
    const bob = db(BOB);
    const onlyInvitation = writeBatch(bob);
    onlyInvitation.update(inv(bob, H), { claimedBy: BOB, claimedAt: serverTimestamp() });
    await assertFails(onlyInvitation.commit());

    const onlyRelationship = writeBatch(bob);
    onlyRelationship.update(rel_(bob, 'codeRel'), { protectedPersonUid: BOB, updatedAt: serverTimestamp() });
    await assertFails(onlyRelationship.commit());

    await assertFails(redeem(db(BOB), BOB, 'codeRel', H, { lock: false }));
  });

  it('a relationship cannot be claimed without its invitation (guessed relationship id)', async () => {
    const eve = db(EVE);
    const batch = writeBatch(eve);
    batch.update(rel_(eve, 'codeRel'), { protectedPersonUid: EVE, updatedAt: serverTimestamp() });
    batch.set(pair(eve, ALICE, EVE), { relationshipId: 'codeRel' });
    await assertFails(batch.commit());
  });

  it('cannot bind someone else, or change anything else while claiming', async () => {
    await assertFails(redeem(db(BOB), BOB, 'codeRel', H, { rel: { protectedPersonUid: EVE } }));
    await assertFails(redeem(db(BOB), BOB, 'codeRel', H, { invite: { claimedBy: EVE } }));
    await assertFails(redeem(db(BOB), BOB, 'codeRel', H, { rel: { status: 'accepted' } }));
    await assertFails(redeem(db(BOB), BOB, 'codeRel', H, { rel: { role: 'friend' } }));
    await assertFails(redeem(db(BOB), BOB, 'codeRel', H, { rel: { protectedPersonDisplayName: 'Bob' } }));
    await assertFails(redeem(db(BOB), BOB, 'codeRel', H, { rel: { guardianDisplayName: 'Mallory' } }));
    await assertFails(redeem(db(BOB), BOB, 'codeRel', H, { rel: { initiatedBy: BOB } }));
    await assertFails(redeem(db(BOB), BOB, 'codeRel', H, { invite: { relationshipId: 'accepted1' } }));
  });

  it('timestamps in the claim are server-controlled', async () => {
    await assertFails(redeem(db(BOB), BOB, 'codeRel', H, { rel: { updatedAt: PAST } }));
    await assertFails(redeem(db(BOB), BOB, 'codeRel', H, { invite: { claimedAt: PAST } }));
  });

  it('the pair lock must name this relationship and this pair', async () => {
    await assertFails(redeem(db(BOB), BOB, 'codeRel', H, { lockFor: 'accepted1' }));
    const bob = db(BOB);
    const batch = writeBatch(bob);
    batch.update(inv(bob, H), { claimedBy: BOB, claimedAt: serverTimestamp() });
    batch.update(rel_(bob, 'codeRel'), { protectedPersonUid: BOB, updatedAt: serverTimestamp() });
    batch.set(pair(bob, EVE, BOB), { relationshipId: 'codeRel' });
    await assertFails(batch.commit());
  });

  it('signed-out callers cannot redeem', async () => {
    await assertFails(redeem(anon(), BOB, 'codeRel', H));
  });
});

describe('invitations: expiry (7 days from server creation)', () => {
  const OLD = sha256('OLD-CODE');
  const FRESH = sha256('FRESH-CODE');

  it('an invitation older than 7 days cannot be fetched or redeemed', async () => {
    await seedInvite('oldRel', OLD, { createdAt: Timestamp.fromMillis(Date.now() - 8 * DAY) });
    await assertFails(getDoc(inv(db(BOB), OLD)));
    await assertFails(redeem(db(BOB), BOB, 'oldRel', OLD));
  });

  it('a 6-day-old invitation still works', async () => {
    await seedInvite('freshRel', FRESH, { createdAt: Timestamp.fromMillis(Date.now() - 6 * DAY) });
    await assertSucceeds(getDoc(inv(db(BOB), FRESH)));
    await assertSucceeds(redeem(db(BOB), BOB, 'freshRel', FRESH));
  });
});

describe('invitations: accept and decline after redeeming', () => {
  beforeEach(async () => {
    await createInvite(db(ALICE), 'codeRel', H);
    await redeem(db(BOB), BOB, 'codeRel', H);
  });

  const accept = () => ({ status: 'accepted', acceptedAt: serverTimestamp(), updatedAt: serverTimestamp() });

  it('the guardian still cannot accept', async () => {
    await assertFails(updateDoc(rel_(db(ALICE), 'codeRel'), accept()));
  });

  it('an unrelated user cannot accept or decline', async () => {
    await assertFails(updateDoc(rel_(db(EVE), 'codeRel'), accept()));
    await assertFails(updateDoc(rel_(db(EVE), 'codeRel'), { status: 'rejected', updatedAt: serverTimestamp() }));
  });

  it('the redeemer accepts (server acceptedAt), then shares their own name', async () => {
    await assertSucceeds(updateDoc(rel_(db(BOB), 'codeRel'), accept()));
    await assertSucceeds(updateDoc(rel_(db(BOB), 'codeRel'),
      { protectedPersonDisplayName: 'Bob', updatedAt: serverTimestamp() }));
    const data = (await getDoc(rel_(db(ALICE), 'codeRel'))).data();
    assert.equal(data.status, 'accepted');
    assert.equal(data.protectedPersonDisplayName, 'Bob');
    assert.equal(data.protectedPersonUid, BOB);
  });

  it('acceptance cannot forge acceptedAt, change uids, role or guardian identity', async () => {
    await assertFails(updateDoc(rel_(db(BOB), 'codeRel'), { ...accept(), acceptedAt: PAST }));
    await assertFails(updateDoc(rel_(db(BOB), 'codeRel'), { ...accept(), guardianUid: BOB }));
    await assertFails(updateDoc(rel_(db(BOB), 'codeRel'), { ...accept(), protectedPersonUid: EVE }));
    await assertFails(updateDoc(rel_(db(BOB), 'codeRel'), { ...accept(), role: 'friend' }));
    await assertFails(updateDoc(rel_(db(BOB), 'codeRel'), { ...accept(), guardianDisplayName: 'Mallory' }));
    await assertFails(updateDoc(rel_(db(BOB), 'codeRel'), { ...accept(), invitationId: sha256('x') }));
  });

  it('the redeemer can only ever share their own name, not the guardian\'s', async () => {
    await updateDoc(rel_(db(BOB), 'codeRel'), accept());
    await assertFails(updateDoc(rel_(db(BOB), 'codeRel'),
      { guardianDisplayName: 'Mallory', updatedAt: serverTimestamp() }));
  });

  it('decline: rejected, no identity shared, and never acceptable later', async () => {
    await assertSucceeds(updateDoc(rel_(db(BOB), 'codeRel'), { status: 'rejected', updatedAt: serverTimestamp() }));
    const data = (await getDoc(rel_(db(ALICE), 'codeRel'))).data();
    assert.equal(data.status, 'rejected');
    assert.equal(data.protectedPersonDisplayName, undefined);
    await assertFails(updateDoc(rel_(db(BOB), 'codeRel'), accept()));
    await assertFails(updateDoc(rel_(db(BOB), 'codeRel'),
      { protectedPersonDisplayName: 'Bob', updatedAt: serverTimestamp() }));
  });

  it('the redeemer cannot cancel; the guardian can, and then nobody can accept', async () => {
    await assertFails(updateDoc(rel_(db(BOB), 'codeRel'), { status: 'cancelled', updatedAt: serverTimestamp() }));
    await assertSucceeds(updateDoc(rel_(db(ALICE), 'codeRel'), { status: 'cancelled', updatedAt: serverTimestamp() }));
    await assertFails(updateDoc(rel_(db(BOB), 'codeRel'), accept()));
  });
});

describe('invitations: cancellation and replay', () => {
  beforeEach(async () => { await createInvite(db(ALICE), 'codeRel', H); });

  it('only the guardian can cancel a pending invitation', async () => {
    await assertFails(updateDoc(rel_(db(EVE), 'codeRel'), { status: 'cancelled', updatedAt: serverTimestamp() }));
    await assertSucceeds(updateDoc(rel_(db(ALICE), 'codeRel'), { status: 'cancelled', updatedAt: serverTimestamp() }));
  });

  it('a cancelled invitation can no longer be fetched or redeemed', async () => {
    await updateDoc(rel_(db(ALICE), 'codeRel'), { status: 'cancelled', updatedAt: serverTimestamp() });
    await assertFails(getDoc(inv(db(BOB), H)));
    await assertFails(redeem(db(BOB), BOB, 'codeRel', H));
  });

  it('accepted, rejected and cancelled invitations cannot be reused', async () => {
    for (const [relId, code, status] of [['r1', 'C1', 'accepted'], ['r2', 'C2', 'rejected'], ['r3', 'C3', 'cancelled']]) {
      await seedInvite(relId, sha256(code), { claimedBy: status === 'cancelled' ? null : BOB,
        protectedPersonUid: status === 'cancelled' ? '' : BOB, status });
      await assertFails(getDoc(inv(db(EVE), sha256(code))));
      await assertFails(redeem(db(EVE), EVE, relId, sha256(code)));
    }
  });

  it('the guardian cannot reopen a cancelled invitation', async () => {
    await updateDoc(rel_(db(ALICE), 'codeRel'), { status: 'cancelled', updatedAt: serverTimestamp() });
    await assertFails(updateDoc(rel_(db(ALICE), 'codeRel'), { status: 'pending', updatedAt: serverTimestamp() }));
  });
});

describe('invitations: one live relationship per pair', () => {
  const H2 = sha256('SECOND-CODE');

  it('the same person cannot redeem a second invitation from the same guardian', async () => {
    await createInvite(db(ALICE), 'codeRel', H);
    await createInvite(db(ALICE), 'codeRel2', H2);
    await assertSucceeds(redeem(db(BOB), BOB, 'codeRel', H));
    await assertFails(redeem(db(BOB), BOB, 'codeRel2', H2));
  });

  it('after the first relationship closes, a new invitation can be redeemed', async () => {
    await createInvite(db(ALICE), 'codeRel', H);
    await createInvite(db(ALICE), 'codeRel2', H2);
    await redeem(db(BOB), BOB, 'codeRel', H);
    await updateDoc(rel_(db(BOB), 'codeRel'), { status: 'rejected', updatedAt: serverTimestamp() });
    await assertSucceeds(redeem(db(BOB), BOB, 'codeRel2', H2));
  });

  it('pair locks are not readable and cannot be written or removed directly', async () => {
    await createInvite(db(ALICE), 'codeRel', H);
    await redeem(db(BOB), BOB, 'codeRel', H);
    await assertFails(getDoc(pair(db(BOB), ALICE, BOB)));
    await assertFails(getDoc(pair(db(ALICE), ALICE, BOB)));
    await assertFails(deleteDoc(pair(db(BOB), ALICE, BOB)));
    await assertFails(setDoc(pair(db(EVE), ALICE, EVE), { relationshipId: 'codeRel' }));
  });
});

describe('invitations: privacy', () => {
  it('redeeming never unlocks profiles', async () => {
    await createInvite(db(ALICE), 'codeRel', H);
    await redeem(db(BOB), BOB, 'codeRel', H);
    await updateDoc(rel_(db(BOB), 'codeRel'), { status: 'accepted', acceptedAt: serverTimestamp(), updatedAt: serverTimestamp() });
    await assertFails(getDoc(user(db(BOB), ALICE)));
    await assertFails(getDoc(user(db(ALICE), BOB)));
    await assertFails(getDocs(query(collection(db(BOB), 'users'), where('email', '==', email(ALICE)))));
  });

  it('the invitation exposes only ids and timestamps (no names or emails)', async () => {
    await createInvite(db(ALICE), 'codeRel', H);
    const data = (await getDoc(inv(db(BOB), H))).data();
    assert.deepEqual(Object.keys(data).sort(),
      ['claimedAt', 'claimedBy', 'createdAt', 'guardianUid', 'relationshipId']);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// Phase 13: location sharing, scoped to accepted relationships.
// guardian_relationships/{id}/locations/{protectedPerson|guardian}
const loc = (firestore, relId, party) =>
  doc(firestore, 'guardian_relationships', relId, 'locations', party);
const MIN = 60 * 1000;
const consent = () => ({ enabledAt: serverTimestamp(), updatedAt: serverTimestamp() });
const fix = (overrides = {}) => ({
  latitude: 12.9716,
  longitude: 77.5946,
  accuracy: 15,
  recordedAt: Timestamp.fromMillis(Date.now() - MIN),
  updatedAt: serverTimestamp(),
  ...overrides,
});

/** Seeds location documents directly (rules off). */
async function seedLocation(relId, party, data) {
  await env.withSecurityRulesDisabled(async (context) => {
    await setDoc(loc(context.firestore(), relId, party), data);
  });
}

const STORED = () => ({
  latitude: 1, longitude: 2, accuracy: 3,
  recordedAt: Timestamp.fromMillis(Date.now() - 5 * MIN), updatedAt: Timestamp.now(),
});

/**
 * Closing an accepted relationship (Phase 14A): one batch that sets
 * status 'removed' and deletes both location documents (deleting a missing
 * document is fine).
 */
function closeRelationship(firestore, relId, { status = 'removed', extra = {}, parties = ['protectedPerson', 'guardian'] } = {}) {
  const batch = writeBatch(firestore);
  batch.update(rel_(firestore, relId), { status, updatedAt: serverTimestamp(), ...extra });
  for (const party of parties) batch.delete(loc(firestore, relId, party));
  return batch.commit();
}

describe('location: seeded families', () => {
  // A second, unrelated family: EVE guards CAROL.
  beforeEach(async () => {
    await env.withSecurityRulesDisabled(async (context) => {
      await setDoc(rel_(context.firestore(), 'eveFamily'), {
        ...relationship('eveFamily', 'accepted'), guardianUid: EVE, protectedPersonUid: 'carol', initiatedBy: EVE,
      });
      await setDoc(user(context.firestore(), 'carol'), profile('carol'));
    });
  });

  describe('protected person: consent and periodic location', () => {
    it('can turn sharing on (consent document, no coordinates)', async () => {
      await assertSucceeds(setDoc(loc(db(BOB), 'accepted1', 'protectedPerson'), consent()));
    });

    it('cannot start by writing coordinates directly (consent comes first)', async () => {
      await assertFails(setDoc(loc(db(BOB), 'accepted1', 'protectedPerson'), fix()));
      await assertFails(setDoc(loc(db(BOB), 'accepted1', 'protectedPerson'), { ...consent(), ...fix() }));
    });

    it('records a location after consent; the guardian can read it', async () => {
      await setDoc(loc(db(BOB), 'accepted1', 'protectedPerson'), consent());
      await assertSucceeds(updateDoc(loc(db(BOB), 'accepted1', 'protectedPerson'), fix()));
      const data = (await getDoc(loc(db(ALICE), 'accepted1', 'protectedPerson'))).data();
      assert.equal(data.latitude, 12.9716);
      assert.ok(data.enabledAt);
    });

    it('cannot record without consent, and cannot recreate sharing after turning it off', async () => {
      await assertFails(updateDoc(loc(db(BOB), 'accepted1', 'protectedPerson'), fix()));
      await setDoc(loc(db(BOB), 'accepted1', 'protectedPerson'), consent());
      await assertSucceeds(deleteDoc(loc(db(BOB), 'accepted1', 'protectedPerson')));
      // A queued periodic update after "off" is refused.
      await assertFails(updateDoc(loc(db(BOB), 'accepted1', 'protectedPerson'), fix()));
      assert.equal((await getDoc(loc(db(BOB), 'accepted1', 'protectedPerson'))).exists(), false);
    });

    it('cannot write the guardian\'s location document', async () => {
      await assertFails(setDoc(loc(db(BOB), 'accepted1', 'guardian'), fix()));
    });

    it('cannot write into another family\'s relationship (fabricate or redirect)', async () => {
      await assertFails(setDoc(loc(db(BOB), 'eveFamily', 'protectedPerson'), consent()));
      await assertFails(setDoc(loc(db(BOB), 'eveFamily', 'guardian'), fix()));
    });

    it('nobody else can write the protected person\'s location', async () => {
      await setDoc(loc(db(BOB), 'accepted1', 'protectedPerson'), consent());
      await assertFails(updateDoc(loc(db(ALICE), 'accepted1', 'protectedPerson'), fix()));
      await assertFails(updateDoc(loc(db(EVE), 'accepted1', 'protectedPerson'), fix()));
      await assertFails(setDoc(loc(db(ALICE), 'accepted1', 'protectedPerson'), consent()));
    });

    it('no ownership or extra fields; consent time is immutable', async () => {
      await setDoc(loc(db(BOB), 'accepted1', 'protectedPerson'), consent());
      const ref = loc(db(BOB), 'accepted1', 'protectedPerson');
      for (const extra of [
        { guardianUid: EVE }, { protectedPersonUid: EVE }, { ownerUid: BOB },
        { address: '1 Main St' }, { deviceModel: 'Pixel' }, { history: [] },
        { enabledAt: serverTimestamp() },
      ]) {
        await assertFails(updateDoc(ref, fix(extra)), JSON.stringify(extra));
      }
      await assertFails(setDoc(loc(db(BOB), 'accepted1', 'protectedPerson'),
        { ...consent(), guardianUid: EVE }));
    });

    it('coordinates, accuracy and times are validated', async () => {
      await setDoc(loc(db(BOB), 'accepted1', 'protectedPerson'), consent());
      const ref = loc(db(BOB), 'accepted1', 'protectedPerson');
      for (const bad of [
        { latitude: 91 }, { latitude: -91 }, { longitude: 181 }, { longitude: -181 },
        { latitude: '12.9' }, { accuracy: -1 }, { accuracy: 'high' },
        { recordedAt: Timestamp.fromMillis(Date.now() + 10 * MIN) }, // future
        { recordedAt: Timestamp.fromMillis(Date.now() - 25 * 60 * MIN) }, // > 1 day old
        { recordedAt: 'now' }, { updatedAt: Timestamp.now() }, // client write time
      ]) {
        await assertFails(updateDoc(ref, fix(bad)), JSON.stringify(bad));
      }
      await assertSucceeds(updateDoc(ref, fix({ accuracy: null })));
    });

    it('a late or replayed fix can never overwrite a newer one', async () => {
      await setDoc(loc(db(BOB), 'accepted1', 'protectedPerson'), consent());
      const ref = loc(db(BOB), 'accepted1', 'protectedPerson');
      const newer = Timestamp.fromMillis(Date.now() - 2 * MIN);
      await assertSucceeds(updateDoc(ref, fix({ recordedAt: newer })));
      await assertFails(updateDoc(ref, fix({ recordedAt: Timestamp.fromMillis(Date.now() - 10 * MIN) })));
      await assertFails(updateDoc(ref, fix({ recordedAt: newer }))); // duplicate
      await assertSucceeds(updateDoc(ref, fix({ recordedAt: Timestamp.fromMillis(Date.now() - MIN) })));
    });

    for (const id of ['pending1', 'rejected1', 'cancelled1', 'removed1']) {
      it(`cannot share for a ${id.replace('1', '')} relationship`, async () => {
        await assertFails(setDoc(loc(db(BOB), id, 'protectedPerson'), consent()));
        await seedLocation(id, 'protectedPerson', { enabledAt: Timestamp.now(), updatedAt: Timestamp.now() });
        await assertFails(updateDoc(loc(db(BOB), id, 'protectedPerson'), fix()));
      });
    }

    it('stops working the moment the relationship is removed', async () => {
      await setDoc(loc(db(BOB), 'accepted1', 'protectedPerson'), consent());
      await updateDoc(loc(db(BOB), 'accepted1', 'protectedPerson'), fix());
      await assertSucceeds(closeRelationship(db(ALICE), 'accepted1'));
      await assertFails(setDoc(loc(db(BOB), 'accepted1', 'protectedPerson'), consent()));
      await assertFails(updateDoc(loc(db(BOB), 'accepted1', 'protectedPerson'),
        fix({ recordedAt: Timestamp.now() })));
      await assertFails(getDoc(loc(db(ALICE), 'accepted1', 'protectedPerson')));
      await assertFails(getDoc(loc(db(BOB), 'accepted1', 'protectedPerson')));
    });
  });

  describe('protected person: pausing', () => {
    const ref = (uid = BOB, id = 'accepted1') => loc(db(uid), id, 'protectedPerson');
    const pause = () => ({ pausedAt: serverTimestamp() });
    const resume = () => ({ pausedAt: deleteField() });
    const sharing = () => ({ enabledAt: PAST, ...STORED() });

    it('keeps the location unchanged, and the guardian sees when', async () => {
      const stored = sharing();
      await seedLocation('accepted1', 'protectedPerson', stored);
      const before = Date.now();
      await assertSucceeds(updateDoc(ref(), pause()));
      const { pausedAt, ...rest } = (await getDoc(ref(ALICE))).data();
      assert.ok(Math.abs(pausedAt.toMillis() - before) < 30 * 1000);
      assert.deepEqual(rest, stored);
    });

    it('works before the first location too', async () => {
      await setDoc(ref(), consent());
      await assertSucceeds(updateDoc(ref(), pause()));
    });

    it('no location is accepted while paused, with or without resuming in the same write', async () => {
      await seedLocation('accepted1', 'protectedPerson', { ...sharing(), pausedAt: PAST });
      await assertFails(updateDoc(ref(), fix()));
      await assertFails(updateDoc(ref(), { ...fix(), ...resume() }));
      await assertFails(updateDoc(ref(), { ...fix(), ...pause() }));
      assert.equal((await getDoc(ref())).data().latitude, 1);
    });

    it('resuming clears it, and locations are accepted again', async () => {
      await seedLocation('accepted1', 'protectedPerson', { ...sharing(), pausedAt: PAST });
      await assertSucceeds(updateDoc(ref(), resume()));
      assert.equal('pausedAt' in (await getDoc(ref(ALICE))).data(), false);
      await assertSucceeds(updateDoc(ref(), fix()));
      // Resuming what isn't paused changes nothing.
      await assertSucceeds(updateDoc(ref(), resume()));
    });

    it('only at the server\'s time, and it can\'t be moved', async () => {
      await seedLocation('accepted1', 'protectedPerson', sharing());
      for (const pausedAt of [PAST, FUTURE, Timestamp.now(), 'now', true, null]) {
        await assertFails(updateDoc(ref(), { pausedAt }), String(pausedAt));
      }
      await assertSucceeds(updateDoc(ref(), pause()));
      await assertFails(updateDoc(ref(), pause()));
      await assertFails(updateDoc(ref(), { pausedAt: PAST }));
    });

    it('nothing else changes with it, pausing or resuming', async () => {
      const others = [
        { latitude: 5 }, { longitude: 5 }, { accuracy: 1 }, { recordedAt: Timestamp.now() },
        { updatedAt: serverTimestamp() }, { enabledAt: serverTimestamp() },
        { latitude: deleteField() }, { reason: 'x' },
      ];
      await seedLocation('accepted1', 'protectedPerson', sharing());
      await assertFails(updateDoc(ref(), { ...fix(), ...pause() }));
      for (const other of others) {
        await assertFails(updateDoc(ref(), { ...pause(), ...other }), Object.keys(other)[0]);
      }
      await seedLocation('accepted1', 'protectedPerson', { ...sharing(), pausedAt: PAST });
      for (const other of others) {
        await assertFails(updateDoc(ref(), { ...resume(), ...other }), Object.keys(other)[0]);
      }
    });

    it('chosen offline: shown without a time until the server has it, after the last location', async () => {
      await seedLocation('accepted1', 'protectedPerson', sharing());
      const bob = db(BOB);
      const mine = loc(bob, 'accepted1', 'protectedPerson');
      const seen = [];
      const stop = onSnapshot(mine, { includeMetadataChanges: true },
        (s) => seen.push({ pending: s.metadata.hasPendingWrites, ...s.data() }));
      await getDoc(mine);
      await disableNetwork(bob);
      const queued = [updateDoc(mine, fix()), updateDoc(mine, pause())];
      await new Promise((done) => setTimeout(done, 200));
      const local = seen.at(-1);
      assert.equal(local.pending, true);
      assert.ok('pausedAt' in local && local.pausedAt === null, 'known at once, not yet confirmed');
      assert.equal('pausedAt' in (await getDoc(ref(ALICE))).data(), false);

      await enableNetwork(bob);
      await Promise.all(queued);
      stop();
      const stored = (await getDoc(ref(ALICE))).data();
      assert.equal(stored.latitude, 12.9716);
      assert.ok(stored.pausedAt);
    });

    it('nobody else pauses or resumes it', async () => {
      await seedLocation('accepted1', 'protectedPerson', sharing());
      for (const uid of [ALICE, EVE, ADMIN]) await assertFails(updateDoc(ref(uid), pause()), uid);
      await assertFails(updateDoc(loc(anon(), 'accepted1', 'protectedPerson'), pause()));
      await seedLocation('accepted1', 'protectedPerson', { ...sharing(), pausedAt: PAST });
      for (const uid of [ALICE, EVE, ADMIN]) await assertFails(updateDoc(ref(uid), resume()), uid);
    });

    it('not without sharing first, nor as part of turning it on', async () => {
      await assertFails(updateDoc(ref(), pause()));
      await assertFails(setDoc(ref(), pause()));
      await assertFails(setDoc(ref(), { ...consent(), ...pause() }));
    });

    it('a guardian\'s location never carries a pause', async () => {
      const mine = loc(db(ALICE), 'accepted1', 'guardian');
      await assertFails(setDoc(mine, { ...fix(), ...pause() }));
      await seedLocation('accepted1', 'guardian', STORED());
      await assertFails(updateDoc(mine, pause()));
      await assertFails(updateDoc(mine, { ...fix(), ...pause() }));
      await assertFails(setDoc(mine, { ...fix(), ...pause() }));
      await assertFails(updateDoc(loc(db(BOB), 'accepted1', 'guardian'), pause()));
    });

    for (const id of ['pending1', 'rejected1', 'cancelled1', 'removed1']) {
      it(`refused for a ${id.replace('1', '')} relationship`, async () => {
        await seedLocation(id, 'protectedPerson', sharing());
        await assertFails(updateDoc(ref(BOB, id), pause()));
        await seedLocation(id, 'protectedPerson', { ...sharing(), pausedAt: PAST });
        await assertFails(updateDoc(ref(BOB, id), resume()));
      });
    }

    it('a paused location can be removed, then shared afresh', async () => {
      await seedLocation('accepted1', 'protectedPerson', { ...sharing(), pausedAt: PAST });
      await assertFails(deleteDoc(ref(ALICE)));
      await assertSucceeds(deleteDoc(ref()));
      await assertSucceeds(setDoc(ref(), consent()));
    });

    it('ending the connection must still remove a paused location', async () => {
      await seedLocation('accepted1', 'protectedPerson', { ...sharing(), pausedAt: PAST });
      await assertFails(closeRelationship(db(ALICE), 'accepted1', { parties: ['guardian'] }));
      await assertSucceeds(closeRelationship(db(ALICE), 'accepted1'));
      await env.withSecurityRulesDisabled(async (context) => {
        const left = await getDoc(loc(context.firestore(), 'accepted1', 'protectedPerson'));
        assert.equal(left.exists(), false);
      });
    });
  });

  describe('guardian: reading protected person location', () => {
    beforeEach(async () => {
      await seedLocation('accepted1', 'protectedPerson', { enabledAt: Timestamp.now(), ...STORED() });
      await seedLocation('eveFamily', 'protectedPerson', { enabledAt: Timestamp.now(), ...STORED() });
    });

    it('reads only their accepted family member\'s location', async () => {
      await assertSucceeds(getDoc(loc(db(ALICE), 'accepted1', 'protectedPerson')));
      await assertFails(getDoc(loc(db(ALICE), 'eveFamily', 'protectedPerson')));
    });

    it('cross-family access is refused both ways', async () => {
      await assertFails(getDoc(loc(db(EVE), 'accepted1', 'protectedPerson')));
      await assertFails(getDoc(loc(db('carol'), 'accepted1', 'protectedPerson')));
      await assertFails(getDoc(loc(db(BOB), 'eveFamily', 'protectedPerson')));
    });

    for (const id of ['pending1', 'rejected1', 'cancelled1', 'removed1']) {
      it(`cannot read for a ${id.replace('1', '')} relationship, even if data was left behind`, async () => {
        await seedLocation(id, 'protectedPerson', { enabledAt: Timestamp.now(), ...STORED() });
        await assertFails(getDoc(loc(db(ALICE), id, 'protectedPerson')));
        await assertFails(getDoc(loc(db(BOB), id, 'protectedPerson')));
      });
    }

    it('cannot list locations or query them across relationships', async () => {
      await assertFails(getDocs(collection(db(ALICE), 'guardian_relationships', 'accepted1', 'locations')));
      await assertFails(getDocs(collectionGroup(db(ALICE), 'locations')));
      await assertFails(getDocs(collectionGroup(db(EVE), 'locations')));
    });

    it('cannot write the protected person\'s location or redirect the relationship', async () => {
      await assertFails(updateDoc(loc(db(ALICE), 'accepted1', 'protectedPerson'), fix()));
      await assertFails(deleteDoc(loc(db(ALICE), 'accepted1', 'protectedPerson')));
      await assertFails(updateDoc(rel_(db(ALICE), 'accepted1'),
        { protectedPersonUid: 'carol', updatedAt: serverTimestamp() }));
      await assertFails(updateDoc(rel_(db(BOB), 'accepted1'),
        { guardianUid: EVE, updatedAt: serverTimestamp() }));
    });

    it('admins and signed-out callers get nothing', async () => {
      await assertFails(getDoc(loc(db(ADMIN), 'accepted1', 'protectedPerson')));
      await assertFails(getDocs(collectionGroup(db(ADMIN), 'locations')));
      await assertFails(getDoc(loc(anon(), 'accepted1', 'protectedPerson')));
      await assertFails(setDoc(loc(anon(), 'accepted1', 'protectedPerson'), consent()));
    });

    it('location never appears through profiles or invitations', async () => {
      await assertFails(getDoc(user(db(ALICE), BOB)));
      const profileData = (await getDoc(user(db(BOB), BOB))).data();
      assert.equal(profileData.latitude, undefined);
    });
  });

  describe('guardian: manual "Share my location"', () => {
    it('shares with an accepted family member, who can read it', async () => {
      await assertSucceeds(setDoc(loc(db(ALICE), 'accepted1', 'guardian'), fix()));
      const data = (await getDoc(loc(db(BOB), 'accepted1', 'guardian'))).data();
      assert.equal(data.longitude, 77.5946);
    });

    it('one batch reaches every accepted relationship', async () => {
      const alice = db(ALICE);
      const batch = writeBatch(alice);
      batch.set(loc(alice, 'accepted1', 'guardian'), fix());
      batch.set(loc(alice, 'withIdentity', 'guardian'), fix());
      await assertSucceeds(batch.commit());
    });

    it('a batch including any non-accepted relationship is refused entirely', async () => {
      const alice = db(ALICE);
      const batch = writeBatch(alice);
      batch.set(loc(alice, 'accepted1', 'guardian'), fix());
      batch.set(loc(alice, 'pending1', 'guardian'), fix());
      await assertFails(batch.commit());
    });

    for (const id of ['pending1', 'rejected1', 'cancelled1', 'removed1']) {
      it(`cannot share with a ${id.replace('1', '')} relationship`, async () => {
        await assertFails(setDoc(loc(db(ALICE), id, 'guardian'), fix()));
      });
    }

    it('a pending invitee cannot read a location shared before they accepted', async () => {
      await seedLocation('pending1', 'guardian', STORED());
      await assertFails(getDoc(loc(db(BOB), 'pending1', 'guardian')));
    });

    it('cannot share into another family, and nobody else can share as them', async () => {
      await assertFails(setDoc(loc(db(ALICE), 'eveFamily', 'guardian'), fix()));
      await assertFails(setDoc(loc(db(EVE), 'accepted1', 'guardian'), fix()));
      await assertFails(setDoc(loc(db(BOB), 'accepted1', 'guardian'), fix()));
    });

    it('unrelated users cannot read the guardian\'s location', async () => {
      await setDoc(loc(db(ALICE), 'accepted1', 'guardian'), fix());
      await assertFails(getDoc(loc(db(EVE), 'accepted1', 'guardian')));
      await assertFails(getDoc(loc(db('carol'), 'accepted1', 'guardian')));
      await assertFails(getDoc(loc(db(ADMIN), 'accepted1', 'guardian')));
    });

    it('sharing again must be newer; no extra fields', async () => {
      await setDoc(loc(db(ALICE), 'accepted1', 'guardian'), fix({ recordedAt: Timestamp.fromMillis(Date.now() - 2 * MIN) }));
      await assertFails(setDoc(loc(db(ALICE), 'accepted1', 'guardian'),
        fix({ recordedAt: Timestamp.fromMillis(Date.now() - 5 * MIN) })));
      await assertSucceeds(setDoc(loc(db(ALICE), 'accepted1', 'guardian'), fix()));
      await assertFails(setDoc(loc(db(ALICE), 'withIdentity', 'guardian'), { ...fix(), enabledAt: serverTimestamp() }));
      await assertFails(setDoc(loc(db(ALICE), 'withIdentity', 'guardian'), { ...fix(), address: 'x' }));
    });

    it('only the two document kinds exist', async () => {
      await assertFails(setDoc(loc(db(ALICE), 'accepted1', 'history'), fix()));
      await assertFails(setDoc(loc(db(BOB), 'accepted1', 'bob'), fix()));
      await assertFails(getDoc(loc(db(ALICE), 'accepted1', 'history')));
    });
  });

  describe('location: retention and cleanup', () => {
    it('the owner can always delete their own location', async () => {
      await setDoc(loc(db(ALICE), 'accepted1', 'guardian'), fix());
      await assertSucceeds(deleteDoc(loc(db(ALICE), 'accepted1', 'guardian')));
      await seedLocation('removed1', 'protectedPerson', { enabledAt: Timestamp.now(), ...STORED() });
      await assertSucceeds(deleteDoc(loc(db(BOB), 'removed1', 'protectedPerson')));
    });

    it('after a relationship closes, either participant can clean up; others cannot', async () => {
      await seedLocation('removed1', 'protectedPerson', { enabledAt: Timestamp.now(), ...STORED() });
      await assertFails(deleteDoc(loc(db(EVE), 'removed1', 'protectedPerson')));
      await assertSucceeds(deleteDoc(loc(db(ALICE), 'removed1', 'protectedPerson')));
    });

    it('while accepted, nobody deletes the other side\'s location', async () => {
      await seedLocation('accepted1', 'protectedPerson', { enabledAt: Timestamp.now(), ...STORED() });
      await seedLocation('accepted1', 'guardian', STORED());
      await assertFails(deleteDoc(loc(db(ALICE), 'accepted1', 'protectedPerson')));
      await assertFails(deleteDoc(loc(db(BOB), 'accepted1', 'guardian')));
    });
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// Phase 14A: relationship and location hardening. Location access follows the
// relationship, so a relationship must not be rewritten, reopened, deleted or
// recreated over stored location, and closing must remove location atomically.

/** A document as stored, read with rules off. */
async function stored(ref) {
  let snapshot;
  await env.withSecurityRulesDisabled(async (context) => {
    snapshot = await getDoc(doc(context.firestore(), ref.path));
  });
  return snapshot;
}

/** Both location documents on [relId], as an accepted family would have. */
async function seedSharing(relId) {
  await seedLocation(relId, 'protectedPerson', { enabledAt: Timestamp.now(), ...STORED() });
  await seedLocation(relId, 'guardian', STORED());
}

describe('hardening: administrators cannot alter relationships', () => {
  beforeEach(async () => { await seedSharing('accepted1'); });

  it('cannot change participants, so cannot redirect location access', async () => {
    const admin = db(ADMIN);
    await assertFails(updateDoc(rel_(admin, 'accepted1'), { guardianUid: EVE }));
    await assertFails(updateDoc(rel_(admin, 'accepted1'), { protectedPersonUid: EVE }));
    await assertFails(updateDoc(rel_(admin, 'accepted1'), { guardianUid: ADMIN, initiatedBy: ADMIN }));
    await assertFails(setDoc(rel_(admin, 'accepted1'), relationship('accepted1', 'accepted', { guardianUid: EVE })));
    assert.equal((await stored(rel_(admin, 'accepted1'))).data().guardianUid, ALICE);
    await assertFails(getDoc(loc(db(EVE), 'accepted1', 'protectedPerson')));
    await assertFails(getDoc(loc(admin, 'accepted1', 'protectedPerson')));
    await assertSucceeds(getDoc(loc(db(ALICE), 'accepted1', 'protectedPerson')));
  });

  it('cannot reopen or re-accept a closed relationship, even with location left behind', async () => {
    await seedSharing('removed1');
    const admin = db(ADMIN);
    const reaccept = { status: 'accepted', acceptedAt: serverTimestamp(), updatedAt: serverTimestamp() };
    for (const id of ['removed1', 'rejected1', 'cancelled1']) {
      await assertFails(updateDoc(rel_(admin, id), { status: 'accepted' }), id);
      await assertFails(updateDoc(rel_(admin, id), reaccept), id);
      await assertFails(updateDoc(rel_(admin, id), { status: 'pending', updatedAt: serverTimestamp() }), id);
    }
    assert.equal((await stored(rel_(admin, 'removed1'))).data().status, 'removed');
    await assertFails(getDoc(loc(db(ALICE), 'removed1', 'protectedPerson')));
  });

  it('cannot close, re-time or delete a relationship, or touch its location', async () => {
    const admin = db(ADMIN);
    await assertFails(closeRelationship(admin, 'accepted1'));
    await assertFails(updateDoc(rel_(admin, 'accepted1'), { status: 'removed', updatedAt: serverTimestamp() }));
    await assertFails(updateDoc(rel_(admin, 'accepted1'), { createdAt: FUTURE }));
    await assertFails(updateDoc(rel_(admin, 'accepted1'), { acceptedAt: null }));
    await assertFails(deleteDoc(rel_(admin, 'accepted1')));
    await assertFails(deleteDoc(loc(admin, 'accepted1', 'protectedPerson')));
    assert.equal((await stored(rel_(admin, 'accepted1'))).data().status, 'accepted');
  });
});

describe('hardening: participants cannot change who a relationship is between', () => {
  const now = serverTimestamp;

  it('not through an identity update', async () => {
    await assertFails(updateDoc(rel_(db(ALICE), 'accepted1'),
      { guardianDisplayName: 'Alice', protectedPersonUid: EVE, updatedAt: now() }));
    await assertFails(updateDoc(rel_(db(ALICE), 'accepted1'),
      { guardianDisplayName: 'Alice', initiatedBy: BOB, updatedAt: now() }));
    await assertFails(updateDoc(rel_(db(BOB), 'accepted1'),
      { protectedPersonDisplayName: 'Bob', guardianUid: EVE, updatedAt: now() }));
  });

  it('not by claiming a relationship that is already bound', async () => {
    await assertFails(updateDoc(rel_(db(EVE), 'pending1'), { protectedPersonUid: EVE, updatedAt: now() }));
    await assertFails(updateDoc(rel_(db(BOB), 'accepted1'), { protectedPersonUid: BOB, updatedAt: now() }));
  });

  it('not while closing', async () => {
    await seedSharing('accepted1');
    for (const extra of [{ guardianUid: EVE }, { protectedPersonUid: EVE }, { initiatedBy: BOB }, { role: 'friend' }]) {
      await assertFails(closeRelationship(db(ALICE), 'accepted1', { extra }), JSON.stringify(extra));
      await assertFails(closeRelationship(db(BOB), 'accepted1', { extra }), JSON.stringify(extra));
    }
    assert.equal((await stored(rel_(db(ALICE), 'accepted1'))).data().status, 'accepted');
  });

  it('not by overwriting an existing relationship as a new invitation', async () => {
    for (const id of ['accepted1', 'removed1', 'rejected1']) {
      await assertFails(setDoc(rel_(db(ALICE), id), invitation(id, { protectedPersonUid: EVE })), id);
    }
  });
});

describe('hardening: closing removes location atomically', () => {
  beforeEach(async () => { await seedSharing('accepted1'); });

  for (const [who, uid] of [['guardian', ALICE], ['protected person', BOB]]) {
    it(`the ${who} closes and removes both locations in one batch`, async () => {
      await assertSucceeds(closeRelationship(db(uid), 'accepted1'));
      assert.equal((await stored(rel_(db(uid), 'accepted1'))).data().status, 'removed');
      assert.equal((await stored(loc(db(uid), 'accepted1', 'protectedPerson'))).exists(), false);
      assert.equal((await stored(loc(db(uid), 'accepted1', 'guardian'))).exists(), false);
    });
  }

  it('closing while any location remains is refused, and nothing changes', async () => {
    await assertFails(updateDoc(rel_(db(ALICE), 'accepted1'), { status: 'removed', updatedAt: serverTimestamp() }));
    await assertFails(closeRelationship(db(ALICE), 'accepted1', { parties: ['guardian'] }));
    await assertFails(closeRelationship(db(BOB), 'accepted1', { parties: ['protectedPerson'] }));
    assert.equal((await stored(rel_(db(ALICE), 'accepted1'))).data().status, 'accepted');
    await assertSucceeds(getDoc(loc(db(ALICE), 'accepted1', 'protectedPerson')));
    await assertSucceeds(getDoc(loc(db(BOB), 'accepted1', 'guardian')));
  });

  it('with no location stored, closing needs no cleanup', async () => {
    await assertSucceeds(updateDoc(rel_(db(BOB), 'withIdentity'), { status: 'removed', updatedAt: serverTimestamp() }));
  });

  it('cleanup of the other side only rides along with a real closure', async () => {
    const alice = db(ALICE);
    const identity = writeBatch(alice);
    identity.update(rel_(alice, 'accepted1'), { guardianDisplayName: 'Alice', updatedAt: serverTimestamp() });
    identity.delete(loc(alice, 'accepted1', 'protectedPerson'));
    await assertFails(identity.commit());
    // accepted -> cancelled is not a valid transition.
    await assertFails(closeRelationship(alice, 'accepted1', { status: 'cancelled' }));
    await assertSucceeds(getDoc(loc(alice, 'accepted1', 'protectedPerson')));
  });

  it('outsiders and admins cannot close and clean up', async () => {
    await assertFails(closeRelationship(db(EVE), 'accepted1'));
    await assertFails(closeRelationship(db(ADMIN), 'accepted1'));
    await assertFails(closeRelationship(anon(), 'accepted1'));
    assert.equal((await stored(loc(db(ALICE), 'accepted1', 'protectedPerson'))).exists(), true);
  });

  it('after closing, nothing can be shared or read again', async () => {
    await closeRelationship(db(BOB), 'accepted1');
    await assertFails(setDoc(loc(db(BOB), 'accepted1', 'protectedPerson'), consent()));
    await assertFails(setDoc(loc(db(ALICE), 'accepted1', 'guardian'), fix()));
    await assertFails(getDoc(loc(db(ALICE), 'accepted1', 'protectedPerson')));
    await assertFails(getDoc(loc(db(BOB), 'accepted1', 'guardian')));
  });

  it('a full code-invitation lifecycle still works, and reconnecting starts without old consent', async () => {
    const H3 = sha256('LIFECYCLE-CODE-1');
    const H4 = sha256('LIFECYCLE-CODE-2');
    const accept = { status: 'accepted', acceptedAt: serverTimestamp(), updatedAt: serverTimestamp() };
    await assertSucceeds(createInvite(db(ALICE), 'life1', H3));
    await assertSucceeds(redeem(db(BOB), BOB, 'life1', H3));
    await assertSucceeds(updateDoc(rel_(db(BOB), 'life1'), accept));
    await assertSucceeds(setDoc(loc(db(BOB), 'life1', 'protectedPerson'), consent()));
    await assertSucceeds(updateDoc(loc(db(BOB), 'life1', 'protectedPerson'), fix()));
    await assertSucceeds(setDoc(loc(db(ALICE), 'life1', 'guardian'), fix()));
    await assertSucceeds(getDoc(loc(db(ALICE), 'life1', 'protectedPerson')));

    await assertSucceeds(closeRelationship(db(BOB), 'life1'));

    // The pair lock can be taken over once the first relationship is closed.
    await assertSucceeds(createInvite(db(ALICE), 'life2', H4));
    await assertSucceeds(redeem(db(BOB), BOB, 'life2', H4));
    await assertSucceeds(updateDoc(rel_(db(BOB), 'life2'), accept));
    const fresh = await getDoc(loc(db(ALICE), 'life2', 'protectedPerson'));
    assert.equal(fresh.exists(), false, 'consent must be given again');
  });

  it('decline and cancel are unchanged', async () => {
    await assertSucceeds(updateDoc(rel_(db(BOB), 'pending1'), { status: 'rejected', updatedAt: serverTimestamp() }));
    await assertSucceeds(setDoc(rel_(db(ALICE), 'new1'), invitation('new1')));
    await assertSucceeds(updateDoc(rel_(db(ALICE), 'new1'), { status: 'cancelled', updatedAt: serverTimestamp() }));
  });
});

describe('hardening: orphaned location documents', () => {
  // Location left under an id whose relationship no longer exists (only
  // possible through a deletion outside the client).
  beforeEach(async () => { await seedSharing('ghost'); });

  it('nobody can read or write them', async () => {
    for (const uid of [ALICE, BOB, EVE, ADMIN]) {
      await assertFails(getDoc(loc(db(uid), 'ghost', 'protectedPerson')), uid);
      await assertFails(getDoc(loc(db(uid), 'ghost', 'guardian')), uid);
    }
    await assertFails(updateDoc(loc(db(BOB), 'ghost', 'protectedPerson'), fix()));
    await assertFails(setDoc(loc(db(ALICE), 'ghost', 'guardian'), fix()));
  });

  it('a relationship cannot be recreated over them, bound or by code', async () => {
    await assertFails(setDoc(rel_(db(ALICE), 'ghost'), invitation('ghost')));
    await assertFails(setDoc(rel_(db(ALICE), 'ghost'), invitation('ghost', { protectedPersonUid: EVE })));
    await assertFails(setDoc(rel_(db(EVE), 'ghost'), invitation('ghost', { guardianUid: EVE, initiatedBy: EVE })));
    await assertFails(createInvite(db(ALICE), 'ghost', sha256('GHOST-CODE')));
    await assertFails(setDoc(rel_(db(ADMIN), 'ghost'), relationship('ghost', 'accepted')));
    // A fresh id is unaffected.
    await assertSucceeds(setDoc(rel_(db(ALICE), 'fresh'), invitation('fresh')));
  });

  it('a single leftover document is enough to refuse', async () => {
    await seedLocation('ghost2', 'guardian', STORED());
    await assertFails(setDoc(rel_(db(ALICE), 'ghost2'), invitation('ghost2')));
    await seedLocation('ghost3', 'protectedPerson', { enabledAt: Timestamp.now() });
    await assertFails(setDoc(rel_(db(ALICE), 'ghost3'), invitation('ghost3')));
  });

  it('clients cannot remove them (Admin SDK only)', async () => {
    await assertFails(deleteDoc(loc(db(ALICE), 'ghost', 'protectedPerson')));
    await assertFails(deleteDoc(loc(db(BOB), 'ghost', 'protectedPerson')));
    await assertFails(deleteDoc(loc(db(ADMIN), 'ghost', 'guardian')));
  });
});
