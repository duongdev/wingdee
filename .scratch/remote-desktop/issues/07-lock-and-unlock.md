# Lock at the end, unlock at the start

Status: ready-for-human
Blocked by: 06

End: the helper locks the Mac when the session ends for any reason, and at once when the connection drops. Start: the phone keeps the Mac password in the Keychain behind Face ID (this device only, lost when Face ID is set up again), sends it inside the encrypted session, and the helper types it at the lock screen. One try only. The password is never on the Mac disk and never in a log.

The owner must be at the Mac for the first tests, because a mistake here locks the owner out.

Done when a session started from outside unlocks the Mac with one Face ID and no typing, a wrong stored password stops the session with a clear message after one try, the Mac is locked within 2 seconds of a drop, and a review of the code confirms that no log line can contain the password.
