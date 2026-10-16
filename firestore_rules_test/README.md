# Firestore security rules tests (dev-only)

Tests for `../firestore.rules`, run against the **local Firestore emulator**
under a `demo-*` project ID. They never read, write or deploy to a real
Firebase project, and nothing here is part of the Flutter app.

## Requirements

- Node.js 20+ and the Firebase CLI (`firebase --version`)
- Java 21+ for the emulator. Android Studio's bundled JDK works, e.g.
  `JAVA_HOME="C:\Program Files\Android\Android Studio\jbr"`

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
