# Privacy screen

Status: ready-for-agent
Blocked by: 04

While a session runs, the physical displays mirror the virtual display and their brightness is 0. At the end the helper puts the mirror setup and the brightness back. If the helper stopped in a session, its next start puts them back. Find the brightness call that works for the built-in display and for the Apple Studio Display.

Done when the Studio Display and the built-in display are dark in a session, both are back after a normal end and after a kill of the helper, and the README says what a monitor that ignores brightness shows.
