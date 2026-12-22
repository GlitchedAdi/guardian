# UI guidelines

Guardian is used by worried people, older people, and people in a hurry. Calm
and legible beats impressive.

## Look

One dark theme. Tokens live in `lib/core/theme`; don't write raw values.

| Token | Use |
| --- | --- |
| `background`, `surface` | Page, then card. No gradients, glows or glass. |
| `primary` (light blue) | Actions and your own messages |
| `safe`, `caution` | A known state, always with a word and an icon |
| `emergency` (red) | Sending an alert and an incoming alert. Nothing else. |
| `error` (light red) | Failures and destructive text buttons |

- Type is Atkinson Hyperlegible Next, chosen for low vision. Nothing is smaller
  than 12.
- Spacing steps are 4, 8, 12, 16, 20, 24, 32 and 48. Pages have a 24 margin.
- Corners are 14 on controls, 18 on cards and large buttons, 24 on sheets.
- Use a card for one person or one thing. Put headings and text on the page.
- Cards have no outline. Separate things with space and one surface step:
  page, then `surfaceContainer` for a card, then `surfaceContainerHigh` for a
  note inside it. Borders are for text fields, outlined buttons and focus.

## Hierarchy

- One thing leads each screen: the person, or the map. If two things compete,
  make one smaller or move it off the screen.
- Size carries the order. Names and titles are 34, 28 or 22; the detail under
  them is 16 in `textSecondary`. Don't step down by one size.
- A home screen shows who, how they are and one action. Settings, sharing
  switches and history live elsewhere.
- Show the main facts and let the same card grow for the rest
  (`ExpandableCard`). Don't open a new screen for three more lines.
- Leave out status chips and metadata nobody acts on.
- Each person keeps one calm colour (`PersonAvatar`), also on the map. It says
  who, never how they are.

## Motion

| When | Use |
| --- | --- |
| The server confirmed it | `SuccessPulse`: one pulse, a ring and a haptic tap, on the thing that succeeded |
| More about the same thing | `ExpandableCard`: it grows; the header doesn't move |
| An icon or label changes | `BlurSwitcher`: it morphs through a blur |
| Something new arrives | `WipeReveal`: it is uncovered, once |
| One of several is open | `FocusStage`: the others dim but still work |
| The end of a list | It resists and springs back (`GuardianScrollBehavior`) |

- Frequent actions animate less. Opening the app or accepting an invitation may
  have an entrance or a pulse. Sending a message, switching tabs or scrolling
  gets press feedback and nothing more. If people see it ten times a day, leave
  the animation out.
- One moment at a time: never pulse two things at once.
- Answer a press at once and show a result or a busy state within 400 ms. A
  page's entrance is over in 360 ms and never delays its content.
- Durations come from `AppMotion`, 120 to 400 ms. Nothing loops except while
  real work is running, and nothing bounces except scrolling.
- Under reduced motion everything is instant; the haptic tap stays.
- A pulse is not a message. Keep the words next to it, and say "sent" only when
  it is.

## Layout

- Touch targets are at least 48 by 48.
- Every screen works at 320 by 568 with double-size text, in landscape and on
  desktop. Text wraps; names are never cut.
- One filled button per screen, for the main action. Make it large (64 high,
  full width) and put it low, where a thumb rests. Everything else is tonal or
  text.
- Every extra choice slows people down. More than two buttons on a screen needs
  a reason.
- The Guardian button floats at the bottom of the dashboard. Leave
  `DashboardLayout.floatingButtonClearance` under scrolling content.

## Words

- Sentence case, short sentences, no exclamation marks.
- Say what is true now. Write "Last location 6 minutes ago", not "Live".
- Say "sent" only after the server confirms it.
- Say what happened and what to do: "Couldn't load messages. Check your
  connection and try again."
- Before asking for consent, say who will see what, and how to stop.
- An empty page says what will appear there. Never show sample data.

## Accessibility

- Status is never shown by colour alone.
- A card reads as one sentence to a screen reader; its buttons stay separate.
- Incoming alerts and results are announced.
- Everything works from a keyboard, with a visible focus ring.
