# Remote desktop: use the Mac from far away

Status: resolved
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

## Research, 2026-12-24

From the web and one probe on macOS 27.3. Nothing below was run as a prototype.

- **Virtual display:** `CGVirtualDisplay` is private API with no entitlement. The classes exist on macOS 27.3 (probed). BetterDisplay and force-hidpi use it on macOS 26 and 27, with HiDPI modes, and can make it the main display. A phone-shaped size is not confirmed: test it.
- **Privacy screen:** no public API. Options, weakest risk first: (1) virtual display as main, physical displays as its mirror, brightness 0; (2) private `CGSConfigureDisplayEnabled`, which turns a panel fully off but leaves it off if the helper is killed; (3) a black cover window. Gamma tables are broken on some macOS 26 builds: do not use them alone.
- **Unlock by typing:** not confirmed on macOS 14 to 27, and there are bad signs (lock screen restrictions added in 2026, lock screen changes in macOS 27). This is the top risk. Capture of the lock screen from a session app is also not confirmed. Both need a spike on the owner's Mac.
- **Lock at the end:** no public API. `SACLockScreenImmediate` (private) is the common way.
- **Login window after a restart:** needs a pre-login agent and a daemon. Out of scope for version one.
- **Video:** ScreenCaptureKit to a VideoToolbox encoder with low-latency rate control, to `AVSampleBufferDisplayLayer` on the phone. HEVC low-latency works on Apple Silicon but is not in the docs: test at start, fall back to H.264. Estimates only: 40 to 80 ms on LAN or direct Tailscale, more through a Tailscale relay; 8 to 15 Mbit/s for sharp text.
- **Sound:** a Core Audio process tap (macOS 14.2+) can mute the Mac speakers while it captures, which fits the privacy screen. It needs its own permission prompt. Start with PCM on LAN; a compressed codec for Tailscale.
- **Network:** Bonjour does not work over Tailscale. The helper reads its own Tailscale address and name and gives them to the phone at pairing. The phone tries LAN first and Tailscale a moment later, and tries again when the network changes.
- **Password on the phone:** a Keychain item with `.biometryCurrentSet`, this device only. It is lost when Face ID is set up again, so the app must offer to enter it again.

## Spikes, 2026-12-24

Run on the owner's MacBook, macOS 27.3. The code is in `.scratch/v2/spikes/`.

- **Virtual display (`vd.m`): works.** Sizes 1314x924, 657x462 and 1180x820 were applied and came online. The display became the main display at once. The script read back the native 2x pixel mode, so the helper must select the HiDPI mode itself.
- **Lock screen (`lock.swift`): works.** `SACLockScreenImmediate` locked the Mac. `screencapture` showed the lock screen, and six test key events from `CGEvent` appeared as six dots in the password field. Not tested: Return with a real password, a display that sleeps, a closed lid, and capture through ScreenCaptureKit.
- **Sound (`tap.swift`): works.** A global process tap with `muteBehavior = .mutedWhenTapped` on a private aggregate device gave samples of a test sound (peak 0.2) after the permission prompt. The IO proc call waited until the prompt was answered. Not tested: that the speakers were silent.

Decision from the owner: the privacy screen of version one is the safe way (physical displays mirror the virtual display, brightness 0).

The spec and the slices are in `.scratch/remote-desktop/`.
