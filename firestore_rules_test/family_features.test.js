// Phase 15: messages, alerts, battery, photos and push devices.
// Runs against the local emulator only (see README.md), in its own demo
// project so it can run alongside rules.test.js.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, it } from 'node:test';

import { assertFails, assertSucceeds, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import {
  Bytes, Timestamp, collection, collectionGroup, deleteDoc, doc, getDoc, getDocs, limit, orderBy, query,
  serverTimestamp, setDoc, updateDoc, writeBatch,
} from 'firebase/firestore';

const ALICE = 'alice'; // guardian
const BOB = 'bob'; // protected person
const EVE = 'eve'; // guardian of someone else
const ADMIN = 'admin';
const PAST = Timestamp.fromDate(new Date('2026-01-01T00:00:00Z'));

let env;
const db = (uid) => env.authenticatedContext(uid, { email: `${uid}@example.com` }).firestore();
const anon = () => env.unauthenticatedContext().firestore();
const rel = (f, id) => doc(f, 'guardian_relationships', id);
const sub = (f, id, ...path) => doc(f, 'guardian_relationships', id, ...path);
const now = () => serverTimestamp();
const ago = (minutes) => Timestamp.fromMillis(Date.now() - minutes * 60_000);

const message = (uid, extra = {}) => ({ senderUid: uid, text: 'On my way', sentAt: now(), ...extra });
const alert = (uid, extra = {}) => ({
  senderUid: uid, message: 'I need help', createdAt: now(), acknowledgedAt: null, ...extra,
});
const place = (extra = {}) => ({
  latitude: 12.97, longitude: 77.59, accuracy: 10, locationRecordedAt: ago(1), ...extra,
});
const photo = (extra = {}) => ({
  image: Bytes.fromUint8Array(new Uint8Array(1000)), takenAt: ago(0), updatedAt: now(), ...extra,
});
const ask = (extra = {}) => ({ status: 'pending', requestedAt: now(), answeredAt: null, ...extra });
const consent = () => ({ enabledAt: now(), updatedAt: now() });
const reading = (extra = {}) => ({ level: 64, charging: false, recordedAt: ago(0), updatedAt: now(), ...extra });

const seed = (write) => env.withSecurityRulesDisabled((c) => write(c.firestore()));
async function stored(path) {
  let snapshot;
  await env.withSecurityRulesDisabled(async (c) => { snapshot = await getDoc(doc(c.firestore(), path)); });
  return snapshot;
}

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-guardian-features',
    firestore: { rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8') },
  });
});
after(async () => { await env?.cleanup(); });

beforeEach(async () => {
  await env.clearFirestore();
  await seed(async (f) => {
    const batch = writeBatch(f);
    batch.set(doc(f, 'users', ADMIN), { uid: ADMIN, role: 'admin' });
    const make = (id, status, g = ALICE, p = BOB) => batch.set(rel(f, id), {
      id, guardianUid: g, protectedPersonUid: p, status, role: 'child', initiatedBy: g,
      createdAt: PAST, acceptedAt: PAST, updatedAt: PAST,
    });
    make('ok', 'accepted');
    make('pending', 'pending');
    make('removed', 'removed');
    make('eveFamily', 'accepted', EVE, 'carol');
    await batch.commit();
  });
});

const OUTSIDERS = [['an outsider', () => db(EVE)], ['an admin', () => db(ADMIN)], ['signed out', anon]];

describe('messages', () => {
  it('both participants can send and read, newest first', async () => {
    await assertSucceeds(setDoc(sub(db(ALICE), 'ok', 'messages', 'm1'), message(ALICE)));
    await assertSucceeds(setDoc(sub(db(BOB), 'ok', 'messages', 'm2'), message(BOB)));
    for (const uid of [ALICE, BOB]) {
      const result = await assertSucceeds(getDocs(query(
        collection(db(uid), 'guardian_relationships', 'ok', 'messages'), orderBy('sentAt', 'desc'), limit(100))));
      assert.equal(result.size, 2);
    }
  });

  for (const [who, f] of OUTSIDERS) {
    it(`${who} can neither send nor read`, async () => {
      await seed((s) => setDoc(sub(s, 'ok', 'messages', 'm'), { senderUid: ALICE, text: 'x', sentAt: PAST }));
      await assertFails(getDoc(sub(f(), 'ok', 'messages', 'm')));
      await assertFails(getDocs(collection(f(), 'guardian_relationships', 'ok', 'messages')));
      await assertFails(setDoc(sub(f(), 'ok', 'messages', 'n'), message(EVE)));
    });
  }

  for (const id of ['pending', 'removed']) {
    it(`a ${id} connection carries no messages, and hides old ones`, async () => {
      await seed((s) => setDoc(sub(s, id, 'messages', 'm'), { senderUid: ALICE, text: 'x', sentAt: PAST }));
      await assertFails(setDoc(sub(db(ALICE), id, 'messages', 'n'), message(ALICE)));
      await assertFails(getDoc(sub(db(ALICE), id, 'messages', 'm')));
      await assertFails(getDoc(sub(db(BOB), id, 'messages', 'm')));
    });
  }

  it('the sender, time and shape cannot be forged', async () => {
    const send = (data) => setDoc(sub(db(ALICE), 'ok', 'messages', 'bad'), data);
    await assertFails(send(message(BOB)));
    await assertFails(send(message(ALICE, { sentAt: PAST })));
    await assertFails(send(message(ALICE, { extra: 1 })));
    await assertFails(send({ senderUid: ALICE, text: 'x' }));
  });

  it('text must be real and at most 2000 characters', async () => {
    const send = (id, text) => setDoc(sub(db(ALICE), 'ok', 'messages', id), message(ALICE, { text }));
    for (const bad of ['', '   \n ', 42, null, 'x'.repeat(2001)]) await assertFails(send('bad', bad));
    await assertSucceeds(send('max', 'x'.repeat(2000)));
    await assertSucceeds(send('emoji', '👨‍👩‍👧 ನಮಸ್ಕಾರ'));
  });

  it('nobody can edit or delete a message', async () => {
    await assertSucceeds(setDoc(sub(db(ALICE), 'ok', 'messages', 'm'), message(ALICE)));
    for (const uid of [ALICE, BOB]) {
      await assertFails(updateDoc(sub(db(uid), 'ok', 'messages', 'm'), { text: 'changed' }));
      await assertFails(deleteDoc(sub(db(uid), 'ok', 'messages', 'm')));
    }
  });

  it('messages cannot be collected across families', async () => {
    await assertFails(getDocs(collectionGroup(db(ALICE), 'messages')));
    await assertFails(getDocs(collectionGroup(db(ALICE), 'alerts')));
  });

  it('stress: 60 messages sent at once from both sides all arrive', async () => {
    const [a, b] = [db(ALICE), db(BOB)];
    await Promise.all(Array.from({ length: 60 }, (_, i) =>
      setDoc(sub(i % 2 ? a : b, 'ok', 'messages', `s${i}`), message(i % 2 ? ALICE : BOB, { text: `#${i}` }))));
    const all = await getDocs(collection(a, 'guardian_relationships', 'ok', 'messages'));
    assert.equal(all.size, 60);
  });
});

describe('read markers', () => {
  it('are private to their owner', async () => {
    await assertSucceeds(setDoc(sub(db(BOB), 'ok', 'reads', BOB), { lastReadAt: ago(5) }));
    await assertSucceeds(setDoc(sub(db(BOB), 'ok', 'reads', BOB), { lastReadAt: now() }));
    await assertSucceeds(getDoc(sub(db(BOB), 'ok', 'reads', BOB)));
    await assertFails(getDoc(sub(db(ALICE), 'ok', 'reads', BOB)));
    await assertFails(setDoc(sub(db(ALICE), 'ok', 'reads', BOB), { lastReadAt: now() }));
    await assertFails(setDoc(sub(db(BOB), 'ok', 'reads', BOB), { lastReadAt: PAST }), 'never moves back');
    await assertFails(setDoc(sub(db(BOB), 'ok', 'reads', BOB), { lastReadAt: ago(-10) }), 'nor ahead');
    await assertFails(setDoc(sub(db(BOB), 'ok', 'reads', BOB), { lastReadAt: 'now' }));
    await assertFails(setDoc(sub(db(EVE), 'ok', 'reads', EVE), { lastReadAt: now() }));
  });
});

describe('leftover data', () => {
  for (const path of [['battery', 'protectedPerson'], ['photos', 'request'], ['photos', 'latest']]) {
    it(`a new relationship can't take over ${path.join('/')}`, async () => {
      const invitation = {
        guardianUid: ALICE, protectedPersonUid: BOB, status: 'pending', role: 'child', initiatedBy: ALICE,
        createdAt: now(), acceptedAt: null, updatedAt: now(),
      };
      await assertSucceeds(setDoc(rel(db(ALICE), 'clean'), invitation));
      await seed((s) => setDoc(sub(s, 'used', ...path), { left: true }));
      await assertFails(setDoc(rel(db(ALICE), 'used'), invitation));
    });
  }
});

describe('alerts', () => {
  it('one batch reaches ten connections (connectionsPerBatch in alerts.dart)', async () => {
    await seed(async (s) => {
      for (let i = 0; i < 10; i++) {
        await setDoc(rel(s, `m${i}`), { guardianUid: ALICE, protectedPersonUid: `p${i}`, status: 'accepted' });
      }
    });
    const f = db(ALICE);
    const batch = writeBatch(f);
    for (let i = 0; i < 10; i++) batch.set(sub(f, `m${i}`, 'alerts', 'a'), alert(ALICE));
    await assertSucceeds(batch.commit());
  });

  it('either participant can alert the other, with or without a place', async () => {
    await assertSucceeds(setDoc(sub(db(ALICE), 'ok', 'alerts', 'a1'), alert(ALICE)));
    await assertSucceeds(setDoc(sub(db(BOB), 'ok', 'alerts', 'a2'), alert(BOB, place())));
    await assertSucceeds(setDoc(sub(db(BOB), 'ok', 'alerts', 'a3'), alert(BOB, place({ accuracy: null }))));
    await assertSucceeds(getDoc(sub(db(ALICE), 'ok', 'alerts', 'a2')));
  });

  for (const [who, f] of OUTSIDERS) {
    it(`${who} can neither send, read nor acknowledge`, async () => {
      await seed((s) => setDoc(sub(s, 'ok', 'alerts', 'a'), { ...alert(BOB), createdAt: PAST }));
      await assertFails(setDoc(sub(f(), 'ok', 'alerts', 'n'), alert(EVE)));
      await assertFails(getDoc(sub(f(), 'ok', 'alerts', 'a')));
      await assertFails(updateDoc(sub(f(), 'ok', 'alerts', 'a'), { acknowledgedAt: now() }));
    });
  }

  it('one batch reaches every family, and fails whole if one is not theirs', async () => {
    await seed((s) => setDoc(rel(s, 'ok2'), {
      guardianUid: ALICE, protectedPersonUid: 'dave', status: 'accepted', role: 'child', initiatedBy: ALICE,
      createdAt: PAST, acceptedAt: PAST, updatedAt: PAST,
    }));
    const f = db(ALICE);
    const good = writeBatch(f);
    for (const id of ['ok', 'ok2']) good.set(sub(f, id, 'alerts', 'b1'), alert(ALICE));
    await assertSucceeds(good.commit());
    const bad = writeBatch(f);
    for (const id of ['ok', 'eveFamily']) bad.set(sub(f, id, 'alerts', 'b2'), alert(ALICE));
    await assertFails(bad.commit());
    assert.equal((await stored('guardian_relationships/ok/alerts/b2')).exists(), false);
  });

  it('invalid content is refused', async () => {
    const send = (extra) => setDoc(sub(db(BOB), 'ok', 'alerts', 'bad'), alert(BOB, extra));
    for (const extra of [
      { senderUid: ALICE }, { message: '  ' }, { message: 'x'.repeat(501) }, { createdAt: PAST },
      { acknowledgedAt: now() }, { priority: 'high' }, { latitude: 1 }, place({ latitude: 91 }),
      place({ longitude: -181 }), place({ accuracy: -1 }), place({ locationRecordedAt: ago(60 * 25) }),
      { accuracy: 5 },
    ]) await assertFails(send(extra));
  });

  it('only the recipient acknowledges, once, with server time', async () => {
    await assertSucceeds(setDoc(sub(db(BOB), 'ok', 'alerts', 'a'), alert(BOB)));
    await assertFails(updateDoc(sub(db(BOB), 'ok', 'alerts', 'a'), { acknowledgedAt: now() }));
    await assertFails(updateDoc(sub(db(ALICE), 'ok', 'alerts', 'a'), { acknowledgedAt: PAST }));
    await assertFails(updateDoc(sub(db(ALICE), 'ok', 'alerts', 'a'), { acknowledgedAt: now(), message: 'x' }));
    await assertSucceeds(updateDoc(sub(db(ALICE), 'ok', 'alerts', 'a'), { acknowledgedAt: now() }));
    await assertFails(updateDoc(sub(db(ALICE), 'ok', 'alerts', 'a'), { acknowledgedAt: null }));
    await assertFails(updateDoc(sub(db(ALICE), 'ok', 'alerts', 'a'), { acknowledgedAt: now() }));
    await assertFails(deleteDoc(sub(db(BOB), 'ok', 'alerts', 'a')));
  });

  it('a closed connection carries no alerts', async () => {
    await assertFails(setDoc(sub(db(BOB), 'removed', 'alerts', 'a'), alert(BOB)));
    await assertFails(setDoc(sub(db(BOB), 'pending', 'alerts', 'a'), alert(BOB)));
  });
});

describe('battery', () => {
  const path = (f, party = 'protectedPerson', id = 'ok') => sub(f, id, 'battery', party);

  it('consent, readings and stopping belong to the protected person', async () => {
    await assertFails(updateDoc(path(db(BOB)), reading())); // no consent yet
    await assertFails(setDoc(path(db(ALICE)), consent()));
    await assertFails(setDoc(path(db(BOB)), { ...consent(), ...reading() }));
    await assertSucceeds(setDoc(path(db(BOB)), consent()));
    await assertSucceeds(updateDoc(path(db(BOB)), reading()));
    await assertSucceeds(getDoc(path(db(ALICE))));
    await assertFails(updateDoc(path(db(ALICE)), reading()));
    await assertFails(deleteDoc(path(db(ALICE))));
    await assertSucceeds(deleteDoc(path(db(BOB))));
    await assertFails(updateDoc(path(db(BOB)), reading())); // can't restart by itself
  });

  it('only sane, newer readings are stored', async () => {
    await assertSucceeds(setDoc(path(db(BOB)), consent()));
    for (const bad of [{ level: 101 }, { level: -1 }, { level: 50.5 }, { level: '50' }, { charging: 'no' },
      { recordedAt: ago(60 * 25) }, { recordedAt: ago(-10) }, { updatedAt: PAST }, { enabledAt: PAST }, { x: 1 }]) {
      await assertFails(updateDoc(path(db(BOB)), reading(bad)));
    }
    await assertSucceeds(updateDoc(path(db(BOB)), reading({ recordedAt: ago(1) })));
    await assertFails(updateDoc(path(db(BOB)), reading({ recordedAt: ago(2) })));
  });

  it('outsiders, other parties and closed connections get nothing', async () => {
    await assertSucceeds(setDoc(path(db(BOB)), consent()));
    for (const [, f] of OUTSIDERS) await assertFails(getDoc(path(f())));
    await assertFails(setDoc(path(db(ALICE), 'guardian'), consent()));
    await assertFails(setDoc(path(db(BOB), 'protectedPerson', 'removed'), consent()));
  });
});

describe('photos', () => {
  const request = (f, id = 'ok') => sub(f, id, 'photos', 'request');
  const latest = (f, id = 'ok') => sub(f, id, 'photos', 'latest');
  const answer = (uid, status, withPhoto) => {
    const f = db(uid);
    const batch = writeBatch(f);
    if (withPhoto) batch.set(latest(f), photo());
    batch.update(request(f), { status, answeredAt: now() });
    return batch.commit();
  };

  it('ask, answer with a photo, ask again', async () => {
    await assertSucceeds(setDoc(request(db(ALICE)), ask()));
    await assertFails(setDoc(request(db(ALICE)), ask())); // no pestering while pending
    await assertSucceeds(answer(BOB, 'sent', true));
    await assertSucceeds(getDoc(latest(db(ALICE))));
    await assertSucceeds(setDoc(request(db(ALICE)), ask()));
  });

  it('declining sends nothing, and "sent" needs a photo', async () => {
    await assertSucceeds(setDoc(request(db(ALICE)), ask()));
    await assertFails(answer(BOB, 'sent', false));
    await assertSucceeds(answer(BOB, 'declined', false));
    assert.equal((await stored('guardian_relationships/ok/photos/latest')).exists(), false);
    await assertFails(answer(BOB, 'sent', true)); // already answered
  });

  it('a guardian can never write a photo or answer for them', async () => {
    await assertSucceeds(setDoc(request(db(ALICE)), ask()));
    await assertFails(setDoc(latest(db(ALICE)), photo()));
    await assertFails(answer(ALICE, 'sent', false));
    await assertFails(setDoc(request(db(BOB), 'ok'), ask()));
  });

  it('the protected person can send unasked and remove their photo', async () => {
    await assertSucceeds(setDoc(latest(db(BOB)), photo()));
    await assertFails(deleteDoc(latest(db(ALICE))));
    await assertSucceeds(deleteDoc(latest(db(BOB))));
  });

  it('photo content is bounded', async () => {
    const bytes = (n) => Bytes.fromUint8Array(new Uint8Array(n));
    for (const bad of [{ image: 'text' }, { image: bytes(0) }, { image: bytes(716801) }, { takenAt: ago(60 * 25) },
      { updatedAt: PAST }, { gps: 'x' }]) await assertFails(setDoc(latest(db(BOB)), photo(bad)));
    await assertSucceeds(setDoc(latest(db(BOB)), photo({ image: bytes(716800) })));
  });

  it('outsiders and closed connections get nothing', async () => {
    await seed((s) => setDoc(latest(s), { ...photo(), updatedAt: PAST }));
    for (const [, f] of OUTSIDERS) {
      await assertFails(getDoc(latest(f())));
      await assertFails(setDoc(request(f()), ask()));
    }
    await assertFails(setDoc(request(db(ALICE), 'removed'), ask()));
    await assertFails(setDoc(sub(db(BOB), 'ok', 'photos', 'archive'), photo()));
  });
});

describe('ending a connection', () => {
  const SHARED = [['locations', 'protectedPerson'], ['locations', 'guardian'], ['battery', 'protectedPerson'],
    ['photos', 'request'], ['photos', 'latest']];
  const end = (uid, targets = SHARED) => {
    const f = db(uid);
    const batch = writeBatch(f);
    batch.update(rel(f, 'ok'), { status: 'removed', updatedAt: now() });
    for (const [c, d] of targets) batch.delete(sub(f, 'ok', c, d));
    return batch.commit();
  };
  const seedShared = () => seed(async (s) => {
    for (const [c, d] of SHARED) await setDoc(sub(s, 'ok', c, d), { updatedAt: PAST });
    await setDoc(sub(s, 'ok', 'messages', 'm'), { senderUid: ALICE, text: 'x', sentAt: PAST });
    await setDoc(sub(s, 'ok', 'alerts', 'a'), { ...alert(BOB), createdAt: PAST });
  });

  for (const uid of [ALICE, BOB]) {
    it(`${uid} removes everything shared in one batch; history becomes unreadable`, async () => {
      await seedShared();
      await assertSucceeds(end(uid));
      for (const [c, d] of SHARED) {
        assert.equal((await stored(`guardian_relationships/ok/${c}/${d}`)).exists(), false, `${c}/${d}`);
      }
      for (const reader of [ALICE, BOB]) {
        await assertFails(getDoc(sub(db(reader), 'ok', 'messages', 'm')));
        await assertFails(getDoc(sub(db(reader), 'ok', 'alerts', 'a')));
      }
    });
  }

  it('works when nothing was ever shared', async () => { await assertSucceeds(end(BOB)); });

  it('is refused while any shared data would be left behind', async () => {
    await seedShared();
    for (let i = 0; i < SHARED.length; i++) {
      await assertFails(end(BOB, SHARED.filter((_, j) => j !== i)));
    }
    assert.equal((await stored('guardian_relationships/ok')).data().status, 'accepted');
  });
});

describe('push devices', () => {
  const device = (f, uid) => doc(f, 'users', uid, 'devices', 'd1');
  it('only the owner registers and removes a device', async () => {
    const data = () => ({ token: 'abc', updatedAt: now() });
    await assertSucceeds(setDoc(device(db(BOB), BOB), data()));
    await assertFails(getDoc(device(db(ALICE), BOB)));
    await assertFails(getDoc(device(db(ADMIN), BOB)));
    await assertFails(setDoc(device(db(ALICE), BOB), data()));
    await assertFails(setDoc(device(db(BOB), BOB), { ...data(), token: '' }));
    await assertFails(setDoc(device(db(BOB), BOB), { ...data(), role: 'admin' }));
    await assertFails(deleteDoc(device(db(ALICE), BOB)));
    await assertSucceeds(deleteDoc(device(db(BOB), BOB)));
  });
});
