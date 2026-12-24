# Remote desktop: use the Mac from far away

Status: needs-triage
Blocked by: none

See the Mac screen on the phone and control it from outside the home network. This is a new product area and needs its own spec before any code.

Open questions:
- How the phone reaches the Mac from the internet: the owner's Tailscale, a relay server, or direct with hole punching. Today there is no account and no server, and the README says so.
- Screen capture and video: ScreenCaptureKit with a hardware H.264 or HEVC stream, and the target delay.
- Security outside the LAN: the pre-shared key is made for a trusted network. Decide on device approval, a lock after idle, and what a stolen phone can do.
- Touch model on a small screen: direct touch or trackpad mode, zoom and pan.
- Sound from the Mac to the phone.

## Decisions so far

From the owner, 2026-12-24.

- **Reach:** the owner's Tailscale, for version one and later. No relay server and no account, so the "no server" promise stays. The app selects the network by itself: LAN at home, Tailscale outside, with no action from the user.
- **Use:** work sessions, not video or games. Sharp text first.
- **Sound:** the sound of the Mac plays on the phone, in version one. Example: the voice answer of Skydive.
- **Control:** trackpad mode first. The layout must be made for the iPhone Duo, mainly its laptop posture (half open).
- **Screen:** the helper makes a virtual display for the session. The user selects its resolution on the phone: an automatic mode, and a list with one recommended.
- **Privacy:** while a session runs, the built-in display and all external displays show nothing.
- **Unlock:** the phone keeps the Mac login password, protected by Face ID or Touch ID. The start of a session unlocks the Mac with no typing.
- **End:** when the session ends, the Mac locks, the displays come back and the virtual display goes away.
