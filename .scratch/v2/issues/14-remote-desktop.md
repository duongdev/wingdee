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
