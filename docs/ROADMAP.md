# Roadmap

## Done

- Accounts, role routing and the design system
- Consent-based connections and invitation codes (Phases 10 to 12)
- Location sharing and hardened rules (Phases 13 and 14)
- Phase 15: messages, alerts, battery, photos on request, ending a connection,
  editing a name, the privacy page, the account list, and opening a location in
  a maps app
- Notification code: functions and device registration, off by default
- Phase 16: the same wheel for the protected person, a Sharing screen instead of
  switches on home, QR invitations, a map in the app, alerts and messages while
  Guardian is closed on Android without a paid plan, and a calmer design

## Before an app store release

- Decide between the Android service and push notifications. The service is free
  but Android only, and Google Play must approve its "special use" type. Push
  also reaches iPhones, and needs the Blaze plan and an APNs key.
- Choose a paid map tile provider if Guardian gets many users: OpenStreetMap's
  own pictures are for light use.
- Replace the iOS bundle ID, still `com.example.guardian`.
- Test on real phones: camera, scanning, permissions, battery, the map, and
  alerts with Guardian closed overnight, on more than one brand.
- **Account deletion.** App stores require it. It needs a function that removes
  the profile, devices and connections of one person.
- Decide how long messages and alerts from ended connections are kept, then
  delete them on a schedule.
- Publish a privacy policy and get it reviewed.

## Worth considering

- Notifications for a new location after a long silence
- Translations
- Paging and server-side search in the account list, which loads 200 accounts

## Ruled out unless the principles change

- **Arrivals and departures.** They need location in the background, which
  Guardian promises never to use.
- **Remote camera or microphone.** No covert access.
- **Read receipts, typing and online indicators.** They turn care into
  monitoring. Alerts are the exception, because the recipient confirms by hand.
- **Location history.** Only the latest location is kept.
