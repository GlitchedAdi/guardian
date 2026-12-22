# Firestore security rules tests (dev-only)

Tests for `../firestore.rules`, run against the **local Firestore emulator**
under a `demo-*` project ID. They never read, write or deploy to a real
Firebase project, and nothing here is part of the Flutter app.

## Requirements

- Node.js 20+ and the Firebase CLI (`firebase --version`)
- Java 21+ for the emulator. Android Studio's bundled JDK works, e.g.
  `C:\Program Files\Android\Android Studio\jbr`. Put its `bin` first on
  `PATH`: the emulator runs whichever `java` it finds there.

## Run

From the repository root:

```sh
npm --prefix firestore_rules_test install
firebase emulators:exec --only firestore --project demo-guardian-rules \
  "npm --prefix firestore_rules_test test"
```

`PERMISSION_DENIED` lines in the output are expected: they are the requests
the rules correctly refuse.

## What is covered

- `users`: ordinary-only creation, immutable role/uid/createdAt, own-email
  binding, own-profile reads only, no listing or email lookup (admin
  excepted), legacy profiles.
- `guardian_relationships`: participant-only reads, guardian-created pending
  invitations stamped with server time, the consent transitions
  (pending→accepted/rejected by the protected person, pending→cancelled by the
  guardian, accepted→removed by either), immutable identity and consent
  fields, delete permissions, retained admin capabilities, legacy records.
- Family identity projection (Phase 11): the guardian maintains only
  `guardianDisplayName` / `guardianEmail` (own account email), the protected
  person only `protectedPersonDisplayName`; identity updates can't touch
  status, timestamps, uids, role or add fields, and never unlock profiles.
- Invitations by code (Phase 12): `invitations/{sha256(code)}` is never
  listable and only fetchable while redeemable; creation is one batch with
  its pending, unbound relationship; redeeming is one batch that claims the
  invitation once, binds the redeemer and takes the
  `guardian_pairs/{guardian}_{protected}` lock; expiry is 7 days from server
  time; replay, partial batches, forged fields and reopening are refused;
  accept/decline/cancel keep the Phase 10 consent model.
- Location (Phase 13): `guardian_relationships/{id}/locations/{protectedPerson|guardian}`
  is readable only by the participants of an accepted relationship; the
  protected person's document exists only with their consent; fixes must be
  valid and strictly newer. Only the protected person can pause (`pausedAt`,
  server time, nothing else in the write); the location stays as it was and no
  fix is accepted until they resume. A guardian's location never has a pause.
- Relationship hardening (Phase 14A): admins have no relationship powers
  through the client (no create for others, update or delete); no client
  deletes relationships; participants, initiator, creation time and role
  can't change, and closed states are final. Removing an accepted
  relationship must delete both location documents in the same batch
  (`getAfter`), and a relationship can't be created over location documents
  left at its id (orphans are unreachable; only the Admin SDK removes them).
- Family features (Phase 15, `family_features.test.js`): messages, private
  read markers, alerts, battery, photos and push devices are open only to the
  participants of an accepted connection; messages and alerts can't be edited
  or deleted, and only the recipient acknowledges an alert, once; battery
  exists only with consent; only the protected person stores a photo; closing
  a connection must delete everything shared in the same batch.
