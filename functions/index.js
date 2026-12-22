import { initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { getMessaging } from 'firebase-admin/messaging';
import { setGlobalOptions } from 'firebase-functions/v2';
import { onDocumentCreated, onDocumentWritten } from 'firebase-functions/v2/firestore';

import { alertNotice, isNewPhotoRequest, messageNotice, notify, photoRequestNotice } from './notify.js';

initializeApp();
setGlobalOptions({ maxInstances: 10 });

const services = () => ({ db: getFirestore(), messaging: getMessaging() });

/** An alert that arrives this late would mislead more than help. */
const RETRY_FOR_MS = 60 * 60 * 1000;

// Retried when sending fails. A repeat replaces the earlier notification on
// the device (same tag), so it is never shown twice.
export const alertCreated = onDocumentCreated(
  { document: 'guardian_relationships/{id}/alerts/{alertId}', retry: true },
  async (event) => {
    if (!event.data || Date.now() - Date.parse(event.time) > RETRY_FOR_MS) return;
    const { id, alertId } = event.params;
    await notify(services(), id, alertNotice(alertId, event.data.data()));
  },
);

export const messageCreated = onDocumentCreated(
  'guardian_relationships/{id}/messages/{messageId}',
  async (event) => {
    if (!event.data) return;
    await notify(services(), event.params.id, messageNotice(event.params.id, event.data.data()));
  },
);

export const photoRequested = onDocumentWritten(
  'guardian_relationships/{id}/photos/request',
  async (event) => {
    if (!isNewPhotoRequest(event.data?.before.data(), event.data?.after.data())) return;
    await notify(services(), event.params.id, photoRequestNotice(event.params.id));
  },
);
