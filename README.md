# Guardian

Guardian keeps families connected with consent. A guardian and the person they
protect connect by scanning a QR code, then share only what each has agreed
to: a location on a map, a battery level, a photo, messages and urgent alerts.

It is built with Flutter and Firebase (Auth, Firestore, Cloud Messaging). Maps
come from OpenStreetMap.

## Download

Get the latest version from
[Releases](https://github.com/GlitchedAdi/guardian/releases/latest).

- **Android:** open the `.apk` on the phone and allow installing from that
  source when asked. If an older test build is installed, uninstall it first.
- **Windows:** unzip the whole folder, then run `guardian.exe`. Windows may warn
  that the publisher is unknown, because the app isn't signed.

Guardian isn't an emergency service. In an emergency, call your local number.

## Run it

You need Flutter 3.44 or later and a Firebase project.

```sh
flutter pub get
flutter run
```

The app is set up for one Firebase project. To use another, run
`flutterfire configure` and `firebase use --add`, then deploy the security rules
(below).

On Android the app is `io.github.empi69.guardian`. A phone with an older build
under another name keeps both; uninstall the old one.

An account becomes an administrator only when `role` is set to `admin` on its
`users/{uid}` document in the Firebase console.

## Test it

```sh
flutter test
```

The Android notification logic has its own unit tests. Run
`flutter build apk --debug` once first: it creates `gradlew`.

```sh
cd android && ./gradlew :app:testDebugUnitTest
```

Rules and functions run against the local Firestore emulator. They need Node.js
22 and Java 21; Android Studio's `jbr` works, and must come first on `PATH`.

```sh
npm --prefix firestore_rules_test install
firebase emulators:exec --only firestore --project demo-guardian-rules "npm --prefix firestore_rules_test test"

npm --prefix functions install
firebase emulators:exec --only firestore --project demo-guardian-functions "npm --prefix functions test"
```

## Deploy

Deploy the rules before releasing an app version that depends on them. Until
then, messages, alerts, battery, photos and ending a connection are refused.

```sh
firebase deploy --only firestore:rules
```

## Make a release

Android releases are signed with a private key set in `android/key.properties`,
which is never committed; `android/app/build.gradle.kts` explains the fields.
Every update needs the same key, so keep a backup of it and its password.

1. Raise `version` in `pubspec.yaml`, including the number after `+`.
2. `flutter build apk --release`
3. `flutter build windows --release`

## Alerts while Guardian is closed

There are two ways. A build uses one of them, never both.

### On Android, on the free plan (the default)

Nothing to deploy. Each person turns on **Alerts when Guardian is closed** on
their home screen or in Settings. A service on their phone then keeps listening
to Firestore: an alert appears on top of whatever is open or over the lock
screen, and messages and photo requests arrive as notifications.

- Whoever should be alerted needs this build, with it turned on, on their own
  phone. It does nothing for iPhones, Windows or a browser.
- The phone asks for a few permissions one at a time: notifications, appearing
  on top, the lock screen, and unrestricted battery use. Xiaomi, Redmi and POCO
  phones also need Autostart and pop-ups from the background.
- Android shows a permanent notification while the service runs.
- The phone must be on and online. It can still stop the service, and "Force
  stop" does so until Guardian is opened again.
- Google Play reviews this kind of service ("special use") before release.

### With push notifications (optional)

This also reaches iPhones and needs no permanent notification, but needs a paid
plan.

1. Move the Firebase project to the Blaze plan, which Cloud Functions require.
2. `firebase deploy --only functions`
3. For iOS, add an APNs key in the Firebase console and the Push Notifications
   capability in Xcode.
4. Build with `--dart-define=GUARDIAN_PUSH=true`. The app then offers
   notifications in Settings and turns the Android service off.

Do step 4 last: the flag makes the app promise delivery.

## Documentation

- [Product](docs/PRD.md): what Guardian does and what it refuses to do
- [Roadmap](docs/ROADMAP.md): what is done, next and ruled out
- [Architecture](docs/ARCHITECTURE.md): how the code fits together
- [Database](docs/DATABASE.md): every document and who can touch it
- [UI guidelines](docs/UI_GUIDELINES.md): design and wording
