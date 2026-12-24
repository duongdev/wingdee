# Entitlements: the lock that is open

Status: ready-for-agent
Blocked by: 01

One question in the code: `Entitlements.allows(feature)`. Yes when the tier is free, when StoreKit 2 says Pro is bought, or when the build flag `UNLOCK_ALL` is on. `Config.xcconfig` in the repo sets `UNLOCK_ALL = YES`, so a build from source has everything; the owner's App Store config sets `NO`. Every tier stays free in this slice, so nothing is locked yet: the owner locks a feature later by changing its tier in the registry.

- Grandfather rule: a feature that was free in the version a user first installed stays free for that user (`AppTransaction.originalAppVersion`).
- Trial: any Pro feature can be turned on for 7 days, one time. The app keeps the start date.
- The gate is at the door only: the Features screen shows a locked feature with a Pro label, and a tap opens the purchase sheet. No check in the protocol or in the helper. The helper stays free.
- Never locked: pairing, security settings, accessibility, and the cancel of the send countdown.

Done when tests cover the three sources of yes, the grandfather rule and the trial dates, a test build with one feature set to pro and `UNLOCK_ALL = NO` shows the lock and the purchase sheet with a StoreKit test file, and the README says that a source build unlocks everything.
