# Database

Cloud Firestore. [firestore.rules](../firestore.rules) is the source of truth;
this page is the summary. All times are server times unless noted.

## `users/{uid}`

`uid`, `name`, `email`, `role` (`user` or `admin`), `createdAt` (device time),
`isOnline`.

Read by its owner and administrators. The owner can't change their role, uid or
creation time.

### `users/{uid}/devices/{sha256(token)}`

`token`, `updatedAt`. Written by the owner, used by Cloud Functions.

## `guardian_relationships/{id}`

One guardian and one protected person.

| Field | Notes |
| --- | --- |
| `guardianUid`, `protectedPersonUid` | Fixed once both are set |
| `status` | See below |
| `role` | `parent`, `child` and so on |
| `invitationId` | The code it came from; never changes |
| `initiatedBy`, `createdAt`, `acceptedAt`, `updatedAt` | |
| `guardianDisplayName`, `guardianEmail` | Written only by the guardian |
| `protectedPersonDisplayName` | Written only by the protected person |

```
pending ── accepted ── removed     either person
   ├────── rejected                the protected person
   └────── cancelled               the guardian
```

Closed states are final. Reconnecting needs a new invitation.

### Subcollections

Only the two participants can read these, and only while the status is
`accepted`. Administrators can't.

| Path | Fields | Who writes |
| --- | --- | --- |
| `locations/protectedPerson` | `enabledAt`, `latitude`, `longitude`, `accuracy`, `recordedAt`, `updatedAt`, `pausedAt` | The protected person. It exists from when they first share until they remove it. |
| `locations/guardian` | The same without `enabledAt` and `pausedAt` | The guardian, about every 15 minutes while they share |
| `battery/protectedPerson` | `enabledAt`, `level`, `charging`, `recordedAt`, `updatedAt` | The protected person. It exists only while they share. |
| `messages/{id}` | `senderUid`, `text` (2,000 characters), `sentAt` | Either; never edited or deleted |
| `reads/{uid}` | `lastReadAt`: when the newest message they saw was sent | That person. The other can't read it. |
| `alerts/{id}` | `senderUid`, `message` (500 characters), `createdAt`, `acknowledgedAt`, optional place | Either; only the recipient sets `acknowledgedAt`, once |
| `photos/request` | `status` (`pending`, `sent`, `declined`), `requestedAt`, `answeredAt` | The guardian asks; the protected person answers |
| `photos/latest` | `image` (at most 700 KiB), `takenAt`, `updatedAt` | The protected person; each photo replaces the last |

`recordedAt` and `takenAt` come from the device. The rules reject times in the
future, with 5 minutes allowed for clock differences.

`pausedAt` is there only while the protected person has paused. Pausing sets it
to the server's time and resuming removes it, and neither write may change
anything else, so the last location stays as it was. While it is there, the
rules refuse new locations. A document without it, such as one from an older
version of the app, is not paused.

A guardian's document can't have `pausedAt`: the protected person could read
it. Whether a guardian is sharing is kept on their own device
(`guardian_shares_location_{uid}` in its preferences). The document still holds
`recordedAt`, which the rules need, but the app never shows it to them.

Changing status to `removed` must delete both locations, the battery and both
photo documents in the same batch.

The app never deletes a relationship. If you do it by hand, delete it
**recursively**: subcollections left behind would become readable to whoever got
a new relationship with the same id.

## `invitations/{sha256(code)}`

`relationshipId`, `guardianUid`, `createdAt`, `claimedBy`, `claimedAt`. The code
itself is never stored. It can be fetched only by exact id, works once and
expires after 7 days.

## `guardian_pairs/{guardianUid}_{protectedPersonUid}`

A lock that prevents two connections between the same two people.
