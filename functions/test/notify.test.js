// Runs against the local Firestore emulator; only the FCM send is a fake.
import assert from 'node:assert/strict';
import { after, before, beforeEach, test } from 'node:test';

import { deleteApp, initializeApp } from 'firebase-admin/app';
import { getFirestore, Timestamp } from 'firebase-admin/firestore';

import { alertNotice, isNewPhotoRequest, messageNotice, notify, photoRequestNotice } from '../notify.js';

let app;
let db;
let sent;
let errors;
const messaging = {
  async sendEachForMulticast(message) {
    sent.push(message);
    const responses = message.tokens.map((t) =>
      errors[t] ? { success: false, error: { code: errors[t] } } : { success: true });
    return { responses, successCount: responses.filter((r) => r.success).length };
  },
};
const send = (notice, id = 'r1') => notify({ db, messaging }, id, notice);
const alert = (from, message = 'I need help') => alertNotice('a1', { senderUid: from, message });

before(() => {
  assert.ok(process.env.FIRESTORE_EMULATOR_HOST, 'Run this through the Firestore emulator (see docs/ARCHITECTURE.md).');
  app = initializeApp({ projectId: 'demo-guardian-functions' });
  db = getFirestore(app);
});
after(() => deleteApp(app));

const connect = (fields = {}) => db.doc('guardian_relationships/r1').set({
  guardianUid: 'g', protectedPersonUid: 'p', status: 'accepted',
  guardianDisplayName: 'Arjun', protectedPersonDisplayName: 'Meera', ...fields,
});
const device = (uid, token) =>
  db.doc(`users/${uid}/devices/${token}`).set({ token, updatedAt: Timestamp.now() });
const tokensOf = async (uid) => (await db.collection(`users/${uid}/devices`).get()).docs.map((d) => d.id).sort();

beforeEach(async () => {
  sent = [];
  errors = {};
  await Promise.all(['users', 'guardian_relationships'].map((c) => db.recursiveDelete(db.collection(c))));
  await Promise.all([connect(), device('g', 'g1'), device('g', 'g2'), device('p', 'p1'), device('x', 'x1')]);
});

test('an alert reaches every device of the other person, and nobody else', async () => {
  assert.equal(await send(alert('p')), 2);
  assert.deepEqual(sent[0].tokens.sort(), ['g1', 'g2']);
  assert.deepEqual(sent[0].notification, { title: 'Alert from Meera', body: 'I need help' });
  assert.equal(sent[0].android.priority, 'high');
  assert.equal(sent[0].android.notification.channelId, 'guardian_alerts');
  assert.equal(await send(alert('g')), 1);
  assert.deepEqual(sent[1].tokens, ['p1']);
  assert.equal(sent[1].notification.title, 'Alert from Arjun');
});

test('a message notification never contains the message', async () => {
  await send(messageNotice('r1', { senderUid: 'p', text: 'the secret' }));
  assert.equal(sent[0].notification.title, 'New message from Meera');
  assert.ok(!JSON.stringify(sent[0]).includes('secret'));
});

test('a photo request goes to the protected person only', async () => {
  await send(photoRequestNotice('r1'));
  assert.deepEqual(sent[0].tokens, ['p1']);
  assert.equal(sent[0].notification.title, 'Arjun asked for a photo');
});

test('only a request that was not already waiting counts as new', () => {
  assert.ok(isNewPhotoRequest(undefined, { status: 'pending' }));
  assert.ok(isNewPhotoRequest({ status: 'declined' }, { status: 'pending' }));
  assert.ok(!isNewPhotoRequest({ status: 'pending' }, { status: 'pending' }));
  assert.ok(!isNewPhotoRequest({ status: 'pending' }, { status: 'sent' }));
  assert.ok(!isNewPhotoRequest({ status: 'pending' }, undefined));
});

for (const status of ['pending', 'rejected', 'cancelled', 'removed']) {
  test(`nothing is sent through a ${status} connection`, async () => {
    await connect({ status });
    assert.equal(await send(alert('p')), 0);
    assert.equal(sent.length, 0);
  });
}

test('nothing is sent for a missing connection, a stranger or someone without devices', async () => {
  assert.equal(await send(alert('p'), 'nope'), 0);
  assert.equal(await send(alert('x')), 0);
  await db.recursiveDelete(db.collection('users/g/devices'));
  assert.equal(await send(alert('p')), 0);
  assert.equal(sent.length, 0);
});

test('devices that are gone are forgotten; the others are kept', async () => {
  errors = { g1: 'messaging/registration-token-not-registered' };
  assert.equal(await send(alert('p')), 1);
  assert.deepEqual(await tokensOf('g'), ['g2']);
});

test('a temporary failure everywhere throws, so an alert is retried, and forgets nothing', async () => {
  errors = { g1: 'messaging/internal-error', g2: 'messaging/server-unavailable' };
  await assert.rejects(send(alert('p')), /Not sent to any device/);
  assert.deepEqual(await tokensOf('g'), ['g1', 'g2']);
});

test('missing names, long text and emoji are handled', async () => {
  await connect({ guardianDisplayName: null, protectedPersonDisplayName: '  ' });
  await send(alert('p', '👩‍👧'.repeat(300)));
  assert.equal(sent[0].notification.title, 'Alert from someone you protect');
  assert.equal([...sent[0].notification.body].length, 200);
  assert.ok(sent[0].notification.body.isWellFormed());
  await send(photoRequestNotice('r1'));
  assert.equal(sent[1].notification.title, 'Your guardian asked for a photo');
});

test('a repeated alert replaces the first; different alerts do not', async () => {
  await send(alert('p'));
  await send(alert('p'));
  await send(alertNotice('a2', { senderUid: 'p', message: 'Again' }));
  const tags = sent.map((m) => m.android.notification.tag);
  assert.equal(tags[0], tags[1]);
  assert.notEqual(tags[0], tags[2]);
});

test('routine notices share one place in the queue of an offline phone', async () => {
  await send(messageNotice('r1', { senderUid: 'p' }));
  await send(photoRequestNotice('r1'));
  await send(alert('p'));
  assert.deepEqual(sent.map((m) => m.android.collapseKey), ['routine', 'routine', 'alert-a1']);
});

test('a hundred alerts at once each reach both devices', async () => {
  const counts = await Promise.all(Array.from({ length: 100 }, (_, i) =>
    send(alertNotice(`s${i}`, { senderUid: 'p', message: `${i}` }))));
  assert.ok(counts.every((c) => c === 2));
});
