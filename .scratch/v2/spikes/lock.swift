import AppKit
func locked() -> Bool { (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool ?? false }
func shot(_ name: String) {
    let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture"); p.arguments = ["-x", "-m", name]
    try? p.run(); p.waitUntilExit()
}
func key(_ code: CGKeyCode) {
    for down in [true, false] { CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down)?.post(tap: .cghidEventTap); usleep(40_000) }
}
print("locked before", locked())
typealias LockFn = @convention(c) () -> Int32
guard let handle = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_NOW),
      let sym = dlsym(handle, "SACLockScreenImmediate") else { print("no SACLockScreenImmediate"); exit(1) }
print("lock call", unsafeBitCast(sym, to: LockFn.self)())
sleep(4)
print("locked after", locked())
guard locked() else { print("not locked: no typing"); exit(2) }
shot("a-locked.png")
// a s d f g h: test characters only
for code: CGKeyCode in [0, 1, 2, 3, 5, 4] { key(code) }
sleep(1)
shot("b-typed.png")
for _ in 0..<8 { key(51) }
sleep(1)
shot("c-cleared.png")
print("done, locked", locked())
