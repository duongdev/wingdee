# Exit at the Mac, and no local input in a session

Status: ready-for-agent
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
