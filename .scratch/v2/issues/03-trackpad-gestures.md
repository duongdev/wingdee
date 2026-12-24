# Pinch and three-finger swipes on the trackpad

Status: resolved
Blocked by: none

The trackpad already has one-finger move, tap, two-finger scroll, two-finger tap and hold-to-drag. Add: a pinch sends zoom in and zoom out, a three-finger swipe up opens Mission Control, and a three-finger swipe left or right changes the Space.

Done when pinch works in Safari and Preview on the real Mac, the swipes work with the default Mission Control shortcuts, and no new gesture moves the cursor, clicks or breaks two-finger scroll.

## Comments

Built on 2026-12-24. Not checked on the iPhone: pinch against scroll, and the swipes. The thresholds in `App/Trackpad.swift` are set by reasoning, not by feel.
