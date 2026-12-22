# Architecture

## Overview

```
Flutter app ── Firestore ── security rules decide every read and write
                   │
                   ├── Android service on the other person's phone (default)
                   └── Cloud Functions ── Cloud Messaging ── their devices (optional)
```

There is no server between the app and Firestore, so
[firestore.rules](../firestore.rules) is the security boundary. The app never
relies on hiding a button.

## Code layout

`lib/core` holds the theme, router and shared widgets. Each folder in
`lib/features` owns one feature:

| Feature | What it owns |
| --- | --- |
| `auth`, `splash` | Accounts, sign-in, routing by role |
| `family` | Connections, and invitations by QR code or typed |
| `dashboard`, `protected` | The guardian's and the protected person's pages, on one wheel (`HaloShell`) |
| `location`, `battery`, `photos` | Things shared with consent, and the map |
| `sharing` | The Sharing screen, and the sentence that says what is shared |
| `messaging`, `alerts` | Things sent |
| `background_alerts` | Listening while Guardian is closed (Android); notifications while it is running (Windows) |
| `push` | This device's push registration, off by default |
| `settings`, `admin` | Name, privacy page, account list |

Small features keep model, repository and providers in one file, such as
`alerts/alerts.dart`, with screens in `presentation/`. State is in Riverpod
providers, and repositories are interfaces so tests can replace them.

## Rules the code follows

- **Confirmed writes.** `confirmedWrite` completes only when the server has the
  data. After 20 seconds it reports *unconfirmed*, which is not *failed*:
  Firestore may still send it later.
- **One shell.** `FamilyShell` surrounds every signed-in family screen. It shows
  incoming alerts and sends shared location and battery, whichever screen is
  open. Add new family screens inside it in `app_router.dart`.
- **Ages stay true.** Anything that says "5 minutes ago" watches
  `locationClockProvider`, which rebuilds it every minute.
- **Hidden pages.** `HaloShell` keeps its pages alive on both homes.
  `PageActive` tells a page whether it is in view, so a hidden conversation is
  never marked read and a hidden map asks for no pictures.
- **One sentence for sharing.** `sharingNowProvider` is the only place that
  decides what "Sharing location and battery" says. Home, Settings and the
  Sharing screen all read it.
- **A pulse means confirmed.** `SuccessPulse` is triggered only after the server
  has answered. For location that is `enabledAt`, a server time that is empty
  until then. The same goes for `pausedAt`: the field without a time is a pause
  the server hasn't confirmed. Nothing is sent from that moment on.
- **Turning sharing off wins.** Readings use `update`, never `set`, so a late
  one can't recreate a document that was deleted to stop sharing.
- **Off means confirmed off.** Firestore hides a deleted document on this
  device before the server has deleted it. `stoppingSharingProvider` remembers
  that, so every screen says "Turning off" until it is true.
- **Ending a connection** closes it and deletes the shared data in one batch.
  The rules refuse to close it if anything would be left.
- **Photos** are stripped of all metadata before sending, by keeping only the
  JPEG segments that make up the picture.

## Invitations

The QR code holds `guardian-invite:v1:` and the code, not a web address, so the
code never reaches a URL or a browser history. Scanning happens on the device
and only fills the code in: the person still reviews who invited them.

## The map

`FamilyMap` draws the latest shared location of each person with `flutter_map`
and OpenStreetMap pictures. No key is needed, but the
[tile policy](https://operations.osmfoundation.org/policies/tiles/) applies: the
app names itself, shows the attribution, caches pictures and asks for them only
while a map is in view. A public release with many users should move to a paid
tile provider; only `mapTileUrl` and the attribution change.

A guardian sees the age of every pin, or when it was paused. The protected person
sees neither for a guardian's location, only that it is the last one shared.
Nothing on the map is live.

## Alerts while Guardian is closed

Cloud Functions need a paid plan, so by default an Android phone listens for
itself. `BackgroundAlertsService` is a foreground service that shares the app's
sign-in and Firestore instance and keeps listeners open.

- An alert is drawn by `AlertView`, in an overlay or over the lock screen, until
  it is answered. If the phone refuses the overlay, its notification remains.
- Message notifications say who wrote, never what. The phone stores what was
  already announced, never the text.
- `BackgroundAlertsSetupScreen` lists what the phone still has to allow and opens
  by itself until that is done or they say "Not now". Home keeps a row for as long
  as something is missing. Its test (`TestNotice`) shows a sample alert and
  message without sending anything.
- It starts again after a restart or an update. "Force stop" ends it until the
  app is opened.
- It runs only for the person who turned it on, and stops at sign-out.
- It never reads the phone's location or battery. Those are still sent only
  while the app is open.
- `NoticeLogic.kt` decides what to announce, without Android or Firebase, so it
  is unit-tested.
- A `GUARDIAN_PUSH` build turns all of this off, so nothing is announced twice.

## Push notifications (optional)

`functions/index.js` listens for new alerts, messages and photo requests.
`functions/notify.js` finds the recipient, sends, and forgets devices that no
longer exist. Only alerts are retried, for up to an hour.

- A message notification says who wrote, never what.
- An alert notification includes its text, because it is urgent.
- A device token belongs to whoever is signed in. It is reset at sign-out, and
  again before registering another person if that failed.
- The Android channel `guardian_alerts` is created in `MainActivity.kt`. The
  name must match the one in `notify.js`.
- The `GUARDIAN_PUSH` build flag controls what the app promises. It is off by
  default. See the [README](../README.md#with-push-notifications-optional).

## Tests

- `test/`: widgets and logic, on fakes. `support/family_app.dart` runs the real
  screens and routes for one signed-in person, and `support/protected_app.dart`
  adds Sharing and a map without a network. All pages of the wheel are mounted,
  so look for text inside one page (`onPage`).
- `android/app/src/test/`: what the phone announces while Guardian is closed.
- `firestore_rules_test/`: what each person can and can't do.
- `functions/test/`: who is notified, against the Firestore emulator.

New screens go in the "nothing overflows" test, which checks small phones,
landscape, desktop and double-size text.
