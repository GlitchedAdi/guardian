# Product

## Who it is for

- **A guardian** looks out for a parent, child, partner or someone else.
- **A protected person** agrees to that, and decides what the guardian sees.
- **An administrator** runs the service and can list accounts.

One person can be both a guardian and protected, and each home links to the
other. Someone with several guardians chooses what each one sees, and an alert
they send goes to all of them.

## Principles

1. **Consent first.** A connection starts only when the protected person
   accepts. Location and battery sharing are off until they turn them on.
2. **Never overstate.** The app says "sent" only when the server confirms it,
   gives every protected person's location an age or the time it was paused, and
   says so when something isn't shared or couldn't be loaded. A guardian's
   location is always called the last shared one, never a live one.
3. **No covert access.** A guardian can ask for a photo. They can't take one.
4. **Keep little.** Only the latest location, battery level and photo exist.
5. **Leaving is easy.** Either person can end a connection at any time.
6. **People first.** A home screen shows people and how to reach them. What is
   shared is chosen on the Sharing screen, not on home.

## What it does

Both sides have the same wheel: Home, Location, Messages, Camera, Alert and
Settings.

| Feature | Guardian | Protected person |
| --- | --- | --- |
| Connect | Shows a QR code, valid for 7 days | Scans or types it, then accepts or declines |
| Location | Sees the latest one on a map, with its age or when it was paused. Can share their own | Turns sharing on, pauses it or removes it; sent about every 15 minutes while the app is open. Sees on a map what the guardian can see, and the guardian's last shared location |
| Battery | Sees the latest level | Turns sharing on or off |
| Messages | Sends and receives text | Sends and receives text |
| Alerts | Sends an urgent message, optionally with a location | Same |
| Photo | Asks for one | Takes, reviews and sends it, asked or not; or says not now |
| End connection | Any time | Any time |

On Android, alerts and messages also arrive while Guardian is closed, once the
phone allows it. A setup screen goes through what is needed and ends with a test.
Until it is done, home says that alerts can't get through.

An alert stays on the recipient's screen until they say they've seen it, and
the sender sees when that was.

### The protected person's home

Who protects them, a large "Send an alert" under the thumb, and "Message". A
photo request appears only while there is one. While anything is shared, an
eye button at the top is there, labelled with what is shared, and opens Sharing.
There are no switches here.

### Sharing

One tap from Settings. For each guardian: what they see right now, the location
and battery switches with what turning them on means, the photo they have, and
what they always see. A guardian shares their own location here too. Nothing
about sharing can be changed anywhere else, including the Location page.

### Pausing location

The two sides are deliberately different.

- **A protected person pauses.** Nothing more is sent. The guardian keeps the
  last location and sees when it was paused and when the location is from, on
  Home, Location and the full map. The protected person is told this before they
  turn sharing on and while it is paused. "Remove my last location" deletes it.
- **A guardian turns theirs off.** The protected person keeps the last location
  and isn't told how old it is or that it stopped. Whether it is on or off they
  read the same words: "Last shared location. They may be somewhere else now."
  The guardian's Sharing screen says so, and offers to remove the location.

## Limits people must understand

- Guardian is not an emergency service. The alert screen says so.
- Alerts and messages arrive while Guardian is closed only on an Android phone
  whose owner turned that on, or in a build with push notifications. Otherwise
  the app must be open, and it says so.
- The phone must be on and online, and may stop Guardian to save battery.
- Maps need a connection. OpenStreetMap sees which area is viewed, but no names.
- Messages are not end-to-end encrypted.
- Messages and alerts stay stored after a connection ends, though neither
  person can read them. That includes a location added to an alert.
