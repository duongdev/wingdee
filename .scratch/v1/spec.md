# Wingdee v1 (working name)

iPhone remote for a Mac that shows on a far screen or TV. Personal tool first, open source later.

## Parts

- **iPhone app** (SwiftUI, iOS 27, iPhone Duo closed and open).
- **Mac helper** (SwiftUI menu bar app, not sandboxed, Developer ID signed). Needs Accessibility, Local Network, and BlackHole 2ch for voice modules.

## Decisions

- Scope: one Mac, same Wi-Fi, no account, no relay, no mirroring, no files, no AI of its own.
- Transport: QUIC (Network.framework) with Bonjour discovery. Datagrams for motion and audio, a reliable stream for keys, clicks and commands. No peer-to-peer Wi-Fi in v1. The app shows a latency readout.
- Pairing: the helper shows a QR code and a 6-digit code. After pairing the link is encrypted and only the paired phone is accepted.
- First screen: one remote surface, no menu. The large area is always a trackpad. A hold button turns on tilt. Talk and keyboard buttons. The app reconnects automatically.
- Tilt mouse: pointer model, like a TV remote. Change of yaw and pitch moves the cursor while the clutch is held. A tap on the clutch is a click.
- Trackpad: one-finger move, tap to click, two-finger tap for right click, two-finger drag to scroll, double-tap-hold to drag.
- Keyboard: a text field in the app sends text to the Mac, so any iPhone keyboard (Spokenly) works. A row of special keys: Esc, Tab, Return, Delete, arrows, Cmd, Opt, Ctrl, Shift.
- Voice modules: config entries, not code. Fields: name, start action (key shortcut or URL), stop action, mode (hold or toggle), uses phone microphone. Defaults: Skydive (`Control+Space`, `Esc Esc`, mic) and Spokenly (`spokenly://start`, `spokenly://stop`, mic). With no module, the talk button is hidden.
- Microphone: the app streams audio to the helper, which plays it into BlackHole. The helper sets BlackHole as default input only while talk is active and then restores the previous input.
- Casting: optional. One Cast button. The Apple TV is set once in helper Settings. The helper drives System Settings > Displays through Accessibility.
- Instant access: one Control Center / Lock Screen control that opens the app.
- Look: dark only, large targets, haptics, usable without a look at the phone.
- Interaction references (21ar/open-ui): 1469223142 Avec Hold and Speak (hold buttons), 1412845561 Apple Measure Level (live motion feedback).

## Deferred

Media and volume, lock and sleep, Spotlight, app switcher, Claude Code session reader, peer-to-peer Wi-Fi, Tailscale remote use, multiple Macs.

## Open risks

- Skydive with a virtual microphone is not tested. BlackHole loads after the next Mac restart.
- Which keys pause Skydive listening without the end of the session.
- Casting script on macOS 27.3.
- Real latency on the home Wi-Fi.
