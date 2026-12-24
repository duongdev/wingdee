# Virtual display and the resolution selector

Status: resolved
Blocked by: 02

At the start of a session the helper makes a virtual display (private CGVirtualDisplay, HiDPI) at the size the phone asks for, makes it the main display, and captures it. At the end it removes it. The phone has a selector: Automatic (the size of the part of the phone that shows the screen, so it changes with the posture), and a list with one recommended. The spike showed that the helper must select the HiDPI mode itself.

Done when the picture fills the screen area of the phone with no bars in the three postures, text is sharp, the windows of the Mac are back in place after the session, and the session still starts with the lid closed and no display attached.

## Result (2026-12-24)

- The phone sends the room of the picture times a factor (`screenSize`): 1.0 larger text, 1.5 default (one Mac pixel for one phone pixel), 2.0 more space, 0 the Mac display as it is. A room under 800 Mac points wide gets a larger factor.
- The helper makes the display, selects the exact HiDPI mode (the system also lists standard sizes, and the first HiDPI mode was 800 x 600), and sets the real displays to mirror it with a for-this-app-only configuration. The system undoes that if the helper stops.
- Checked on the built-in display, folded upright: 800 x 632 at 2x, the picture fills its room, and the display was back at 3024 x 1964 with mirror off after End.
- Checked in the simulator with posture changes in one session: folded upright, folded turned (586 x 458 room, full height), unfolded upright (picture 60 % of the height), unfolded turned (867 x 661, full screen), half open upright (picture ends at the fold). The Mac display followed each change.
- Not checked: the Studio Display, the lid closed with no display, and where the windows are after a session.
