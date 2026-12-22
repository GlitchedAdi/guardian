/** Created by the Android app (MainActivity.kt); must stay the same there. */
export const ALERT_CHANNEL = 'guardian_alerts';

/** Push services say this device will never receive anything again. */
const GONE = new Set([
  'messaging/registration-token-not-registered',
  'messaging/invalid-registration-token',
]);

/** The most tokens FCM accepts in one send. */
const MAX_TOKENS = 500;

const short = (text, max) => {
  const characters = [...String(text ?? '')];
  return characters.length <= max ? characters.join('') : `${characters.slice(0, max - 1).join('')}…`;
};

// A notice: who it's from (a uid, or null for the guardian), what it says,
// and a tag that makes a repeat replace the earlier one.

export const alertNotice = (alertId, alert) => ({
  from: alert.senderUid,
  title: (name) => `Alert from ${name}`,
  body: short(alert.message, 200),
  tag: `alert-${alertId}`,
  urgent: true,
});

/** Says who wrote, never what: it shows on a locked screen. */
export const messageNotice = (relationshipId, message) => ({
  from: message.senderUid,
  title: (name) => `New message from ${name}`,
  tag: `messages-${relationshipId}`,
});

export const photoRequestNotice = (relationshipId) => ({
  from: null,
  title: (name) => `${name} asked for a photo`,
  body: 'You choose whether to take and send one.',
  tag: `photo-${relationshipId}`,
});

/** A request that wasn't already waiting for an answer. */
export const isNewPhotoRequest = (before, after) =>
  after?.status === 'pending' && before?.status !== 'pending';

/**
 * Sends [notice] to every device of the other person in the connection.
 * Returns how many devices got it. Throws when a device might still get it on
 * another try and none did.
 */
export async function notify({ db, messaging }, relationshipId, notice) {
  const connection = (await db.doc(`guardian_relationships/${relationshipId}`).get()).data();
  // Ended between the write and now: nothing more reaches the other person.
  if (connection?.status !== 'accepted') return 0;

  const { guardianUid, protectedPersonUid } = connection;
  const from = notice.from ?? guardianUid;
  if (from !== guardianUid && from !== protectedPersonUid) return 0;
  const fromGuardian = from === guardianUid;
  const to = fromGuardian ? protectedPersonUid : guardianUid;
  if (!to || to === from) return 0;
  const name = short(
    (fromGuardian ? connection.guardianDisplayName : connection.protectedPersonDisplayName)?.trim()
      || (fromGuardian ? 'your guardian' : 'someone you protect'),
    80,
  );

  const devices = (await db.collection(`users/${to}/devices`).orderBy('updatedAt', 'desc').limit(MAX_TOKENS).get()).docs
    .filter((d) => typeof d.data().token === 'string');
  if (devices.length === 0) return 0;

  const title = notice.title(name);
  const { responses, successCount } = await messaging.sendEachForMulticast({
    tokens: devices.map((d) => d.data().token),
    notification: { title: title[0].toUpperCase() + title.slice(1), ...(notice.body && { body: notice.body }) },
    android: {
      priority: notice.urgent ? 'high' : 'normal',
      // FCM keeps only four keys for a device that is offline. Everything
      // routine shares one, which leaves the others to alerts.
      collapseKey: notice.urgent ? notice.tag : 'routine',
      notification: { tag: notice.tag, ...(notice.urgent && { channelId: ALERT_CHANNEL }) },
    },
    apns: {
      headers: { 'apns-priority': notice.urgent ? '10' : '5', 'apns-collapse-id': notice.tag.slice(0, 64) },
      payload: { aps: { sound: 'default' } },
    },
  });

  const failed = responses.flatMap((r, i) => (r.success ? [] : [{ code: r.error?.code, device: devices[i] }]));
  const gone = failed.filter((f) => GONE.has(f.code));
  await Promise.all(gone.map((f) => f.device.ref.delete()));
  if (successCount === 0 && failed.length > gone.length) {
    throw new Error(`Not sent to any device: ${failed.find((f) => !GONE.has(f.code)).code}`);
  }
  return successCount;
}
