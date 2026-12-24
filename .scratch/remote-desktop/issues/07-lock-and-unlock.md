# Lock at the end, unlock at the start

Status: needs-triage
Blocked by: 06

End: the helper locks the Mac when the session ends for any reason, and at once when the connection drops. Start: the phone keeps the Mac password in the Keychain behind Face ID (this device only, lost when Face ID is set up again), sends it inside the encrypted session, and the helper types it at the lock screen. One try only. The password is never on the Mac disk and never in a log.

The owner must be at the Mac for the first tests, because a mistake here locks the owner out.

Done when a session started from outside unlocks the Mac with one Face ID and no typing, a wrong stored password stops the session with a clear message after one try, the Mac is locked within 2 seconds of a drop, and a review of the code confirms that no log line can contain the password.

## Result

Built. Lock: `MacLock.lock()` (`SACLockScreenImmediate`) runs when a session ends for any reason: End, a drop, a stalled viewer, Escape at the Mac, remote desktop off. Measured: locked in less than 0.1 s after the viewer left. The displays stay dark for 1 second more, so the desktop does not show before the lock screen. Helper setting "Lock the Mac when a session ends" (default on).

Unlock: `App/MacPassword.swift` keeps the password in a Keychain item with `.biometryCurrentSet`, this device only. The hello message tells the phone if the Mac is locked. In a session at the lock screen the phone asks for Face ID one time and sends `.unlock(password:)`. The helper types it and presses Return, one try for each lock. No log line contains a command or typed text (checked by grep of every `Log.add`).

Found: a sleeping display gives no picture and the virtual display does not appear. The helper now wakes the display at the start of a session and keeps it awake. ScreenCaptureKit shows the lock screen.

Not tested: the unlock with a real password (needs the owner and the real iPhone), a wrong stored password, a closed lid.
