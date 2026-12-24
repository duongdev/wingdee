# Wingdee v2: roadmap

Written on 2026-12-24. The owner wants all of these, in slices, in this order. One slice is one issue file in `issues/`, and each slice ships by itself.

## Goal

Make Wingdee useful for more people. First finish the sofa case (a Mac that shows on a TV, in the same room). Then let the owner use the Mac from far away. Then support other systems.

## Why this order

Other iPhone-to-Mac remotes (Remote Mouse & Keyboard, Rowmote, Remote Buddy Mobile, Sofa, CommandDeck, Helm) nearly all have media keys, an app launcher and system commands. Wingdee has none of them. None of them has raise to talk, push to send or voice modules. So phase 1 closes the gap first, then adds what makes the app better for power users, then makes it easy to start. This came from vendor pages and reviews, not from measured user demand.

## Decisions

Made on 2026-12-24.

- **Simple first, deep on request.** One registry lists every optional feature. A feature that is off is hidden, not greyed out. A Features screen in Settings shows all of them.
- **Presets.** A preset is a button layout plus the set of features that are on. The app comes with some, and a user can make their own. Onboarding is one question that picks a preset.
- **Money.** The iPhone app goes to the App Store: free, with a one-time Pro purchase and a tip jar. No ads, and not paid up front. A subscription only if remote desktop needs a relay server that costs money each month. The helper is free.
- **Open source stays.** The licence stays MIT. A build from source has every feature (`UNLOCK_ALL = YES` in the repo's config). The name Wingdee and the icon are not covered by the licence.
- **Lock later.** Every feature has a tier, and every tier is free until the owner changes it. A feature that was free when a user installed stays free for that user. The gate is at the Features screen only, never in the protocol or the helper.
- **Never locked:** pairing, security settings, accessibility, and the cancel of the send countdown.
- **No free shell commands from the phone.** A script runs only through a macOS Shortcut.

## Order change

On 2026-12-24, after slices 01 to 03 were built, the owner moved remote desktop (slice 14) to be next: the owner needs it now. It is no longer blocked by the store release. Slices 04 to 13 come after it, in their order.

## Phase 1: the sofa (Mac and TV in the same room)

| Slice | What | Why here |
|---|---|---|
| 01 | Feature registry and Features screen | Every later feature plugs into it |
| 02 | Media, volume and system buttons | Smallest work, largest gap |
| 03 | Pinch and three-finger swipes | Two-finger scroll exists; these are the gestures still missing |
| 04 | App launcher and switcher | The third thing every competitor has |
| 05 | Buttons that run a Shortcut | Power users build the rest themselves |
| 06 | Presets | Needs the registry and the new buttons |
| 07 | Presentation mode | A preset plus a laser dot; adds teachers and speakers |
| 08 | Wake the Mac | Needs a test on real hardware first |
| 09 | Clipboard both ways | Small, independent |
| 10 | Onboarding that picks a preset | After the features it must show exist |
| 11 | Vietnamese interface | After onboarding, so its text is translated one time |
| 12 | Entitlements: the lock that is open | Before the store; locks nothing yet |
| 13 | App Store release with Pro, and a signed helper | Last: it opens the app to non-developers, and it needs the owner |

Slices 03, 04, 05, 08 and 09 do not depend on each other.

## Phase 2: away from the Mac

| Slice | What |
|---|---|
| 14 | Remote desktop: see and control the Mac from outside the home network |

This changes two promises of the README: "no account and no server" and "your Wi-Fi only". It needs a spec and a security review before code.

## Phase 3: other systems

| Slice | What |
|---|---|
| 15 | Helper for Windows |
| 16 | Helper for Linux |
| 17 | App for Android |

The first step of phase 3 is to write the protocol down with test vectors. Today the protocol is only in the WingdeeKit code.

## Also open

- The product video: see `video/README.md`. A new feature that is worth showing gets a scene.
- README screenshots show the state of 2026-12-24.

## Out of scope for v2

- An account system. If phase 2 needs a relay, decide then.
