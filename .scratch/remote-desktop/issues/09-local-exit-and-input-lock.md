# Exit at the Mac, and no local input in a session

Status: needs-triage
Blocked by: 06
Ships with: 07

Idea from the owner (2026-12-24). The cover of the privacy screen has a button: "End remote control and lock". It ends the session and locks the Mac at once. The owner can then log in as usual. Any other person gets only the lock screen. This is also the way out if the helper hangs with the input lock on.

Input lock: while a session runs, the helper drops the events of the real keyboard and trackpad (event tap; the helper has Accessibility). Only the input of the phone goes through. The brightness keys are blocked by the same step.

To solve in the build:

- The cover ignores mouse events today, so the input of the phone reaches what is under it. The button must take a click of the real mouse and must not take a click from the phone, and the phone must not see it (the cover is left out of the capture).
- With the input lock on, the click on the button must still go through. Decide: let real clicks through only inside the frame of the button, or use a key that is held (for example Escape for 2 seconds).
- The lock call is the one of slice 07. The session must not end without the lock.
- A helper that hangs: macOS turns an event tap off after a timeout. Test what the Mac does then.

Done when a person at the Mac cannot type, click or change the brightness in a session, the button ends the session and the Mac shows the lock screen within 2 seconds, and a hung helper (SIGSTOP in a test) does not leave the keyboard dead.

## Result

Built in `Helper/Session.swift`. `InputLock` is an event tap at the HID level that drops keyboard, mouse, scroll, gesture and system-key events that come from a real device (source process 0). Events from programs go through, so the phone and voice modules work. Helper setting "Block this keyboard and trackpad in a session" (default on).

Way out: hold Escape for 2 seconds. The session ends and the Mac locks. This replaced the button on the cover: a button needs clicks to go through the lock, and the pointer can be anywhere. The cover shows the instruction as text. A real key or click lights the displays to 50 % for 4 seconds so the text can be read; the cover hides the session.

Tested: the phone moves the pointer with the lock on. Hung helper (SIGSTOP): the first event waits (10 s or less), then macOS turns the tap off and events go through. 

Not tested: a real keyboard and trackpad (needs a person at the Mac): that keys and clicks are dropped, that the brightness keys are dropped, that Escape for 2 seconds ends and locks. At the lock screen macOS uses secure input, so the password field gets real keys: the owner can unlock at the Mac in a session.
