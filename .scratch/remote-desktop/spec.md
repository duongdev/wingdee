# Remote desktop

Written on 2026-12-24. Research and spike results are in `../v2/issues/14-remote-desktop.md`; the spike code is in `../v2/spikes/`.

## Goal

The owner leaves home, opens Wingdee on the iPhone Duo, and works on the Mac: sees its screen, controls it with the remote that exists today, and hears its sound. Nobody at the Mac sees the work. When the session ends, the Mac is locked.

## Decisions

- **Reach:** the user's own Tailscale. No relay server, no account. The app selects LAN or Tailscale by itself.
- **Use:** work sessions with sharp text. Not video, not games.
- **Control:** trackpad mode (the remote of today, with the Mac screen above it). Direct touch is later.
- **Main device:** iPhone Duo. Laptop posture first: the fold is level, the top half shows the Mac, the bottom half has the controls. Then flat open, then folded with zoom and pan.
- **Screen:** a virtual display that the helper makes for the session and makes the main display. The phone selects its size: automatic (fits the part of the phone that shows it), or from a list with one recommended.
- **Privacy screen:** the physical displays mirror the virtual display and go to brightness 0. Version one accepts that a monitor that ignores brightness shows a dim picture.
- **Sound:** the Mac sound plays on the phone, and the Mac speakers are silent during the session.
- **Unlock:** the phone keeps the Mac login password in its Keychain behind Face ID, on this device only. The start of a session types it at the lock screen. The password is never stored on the Mac and never written to a log.
- **End:** the Mac locks, the displays come back, the virtual display goes away. A dropped connection is an end: the Mac locks at once, with no wait. The owner's Mac never locks by itself, so this lock is the only one.
- **The owner's setup:** the lid is closed with an Apple Studio Display attached. A script keeps the Mac awake with the lid closed and no display.

## Rules for security

- Remote desktop is off in the helper until the user turns it on.
- A session starts only after Face ID on the phone.
- One try for the password. If the Mac stays locked, the session stops and says so: no second try, so a wrong stored password cannot lock the account.
- If the helper stops in a session, the next start of the helper puts the displays and the sound back.
- The pairing key stays the only key. A phone that is not paired cannot connect over Tailscale either.

## Out of scope for version one

A Mac at the login window after a restart, direct touch on the screen, more than one display at a time, file transfer, a relay server.

## Slices

| Slice | What | Why here |
|---|---|---|
| 01 | Reach the Mac over Tailscale, selected by itself | Every other slice needs it away from home, and it makes the remote of today work from outside |
| 02 | See the Mac screen on the phone | The tracer: capture, encode, send, decode, show |
| 03 | Layouts for the Duo: laptop posture, flat, folded | Needs a picture to lay out |
| 04 | Virtual display and the resolution selector | Makes the picture fit the phone |
| 05 | Mac sound on the phone | Independent of 03 and 04 |
| 06 | Privacy screen | Needs the virtual display |
| 07 | Lock at the end, unlock at the start | Last: it is the part that can lock the owner out, so it comes when the rest is stable |
| 08 | Quality on slow paths | After real use shows the need |
