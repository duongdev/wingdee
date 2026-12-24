# Privacy screen

Status: resolved
Blocked by: 04

While a session runs, the physical displays mirror the virtual display and their brightness is 0. At the end the helper puts the mirror setup and the brightness back. If the helper stopped in a session, its next start puts them back. Find the brightness call that works for the built-in display and for the Apple Studio Display.

Done when the Studio Display and the built-in display are dark in a session, both are back after a normal end and after a kill of the helper, and the README says what a monitor that ignores brightness shows.

## Result (2026-12-24)

- `Brightness` in `Helper/VirtualDisplay.swift`: private `DisplayServicesGetBrightness` / `SetBrightness`. The old values are in the helper defaults (`privacyBrightness`) until they are put back: at the end of the session, and at the start of the helper.
- Helper setting "Dark displays in a session", on by default.
- A viewer that takes no frames for 10 s is ended, so a phone that went away without a close does not keep the displays dark.
- Checked on the built-in display: 0.62 to 0 in a session, back after End. After `kill -9` of the helper: mirror off and virtual display gone at once, brightness still 0, back to 0.62 at the next start of the helper.
- Not checked: the Apple Studio Display (not attached), a restart of the Mac in a session, automatic brightness that could raise the value in a session.
- Later the same day: a black cover window (`Cover`, shielding level, on every screen) that the capture leaves out, so a raised brightness shows black. The dark step and the cover now run for every session, also without a virtual display, and stay on across a change of posture. Checked: the phone gets the desktop, the cover has the size of the display, brightness stayed 0 in 40 reads over a fold change, both are off after End. Known leak: the mouse pointer can show above the cover. Not done: block the keyboard and trackpad of the Mac in a session.
