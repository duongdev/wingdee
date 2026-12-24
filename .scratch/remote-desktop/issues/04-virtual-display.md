# Virtual display and the resolution selector

Status: ready-for-agent
Blocked by: 02

At the start of a session the helper makes a virtual display (private CGVirtualDisplay, HiDPI) at the size the phone asks for, makes it the main display, and captures it. At the end it removes it. The phone has a selector: Automatic (the size of the part of the phone that shows the screen, so it changes with the posture), and a list with one recommended. The spike showed that the helper must select the HiDPI mode itself.

Done when the picture fills the screen area of the phone with no bars in the three postures, text is sharp, the windows of the Mac are back in place after the session, and the session still starts with the lid closed and no display attached.
