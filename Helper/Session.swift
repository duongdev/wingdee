import AppKit
import WingdeeKit

/// The lock screen of the Mac.
enum MacLock {
    static var locked: Bool { (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool ?? false }

    /// No public call locks the screen at once. This is the one the menu bar uses.
    static var canLock: Bool { dlopen(path, RTLD_NOW).map { dlsym($0, "SACLockScreenImmediate") != nil } ?? false }
    private static let path = "/System/Library/PrivateFrameworks/login.framework/Versions/Current/login"

    /// Locks and checks, for 5 seconds at most.
    static func lockAndCheck(tries: Int = 0) {
        lock()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            if locked { return }
            if tries < 10 { lockAndCheck(tries: tries + 1) } else { Log.add("the Mac did NOT lock in 5 seconds") }
        }
    }

    static func lock() {
        typealias Lock = @convention(c) () -> Int32
        guard let library = dlopen(path, RTLD_NOW),
              let symbol = dlsym(library, "SACLockScreenImmediate") else { Log.add("no lock call on this macOS: the Mac is NOT locked"); return }
        let result = unsafeBitCast(symbol, to: Lock.self)()
        Log.add("lock the Mac: \(result == 0 ? "done" : "error \(result)")")
    }
}

/// In a session, the keyboard and trackpad of the Mac do nothing: a person at the Mac cannot use the unlocked Mac.
/// Events that a program made (the phone through this helper, a voice module that types) go through.
/// The way out at the Mac: hold Escape for 2 seconds. The session ends and the Mac locks.
/// The tap goes away with the process, and macOS turns off a tap that does not answer, so a crash or a hang cannot leave the keyboard dead.
final class InputLock {
    static let shared = InputLock()
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var escapeDown: Date?
    private var lastHint = Date.distantPast
    var onExit: (() -> Void)?
    var onInput: (() -> Void)?

    var isOn: Bool { tap != nil }

    func start() {
        guard tap == nil, UserDefaults.standard.object(forKey: "inputLock") as? Bool ?? true else { return }
        var mask: CGEventMask = 0
        let types: [CGEventType] = [.keyDown, .keyUp, .flagsChanged, .mouseMoved, .leftMouseDown, .leftMouseUp, .leftMouseDragged, .rightMouseDown, .rightMouseUp, .rightMouseDragged,
                                    .otherMouseDown, .otherMouseUp, .otherMouseDragged, .scrollWheel]
        for type in types { mask |= 1 << type.rawValue }
        // 14: the brightness, volume and media keys. 29: trackpad gestures.
        mask |= 1 << 14 | 1 << 29
        guard let tap = CGEvent.tapCreate(tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask, callback: { _, type, event, info in
            guard let info else { return Unmanaged.passUnretained(event) }
            return Unmanaged<InputLock>.fromOpaque(info).takeUnretainedValue().handle(type, event)
        }, userInfo: Unmanaged.passUnretained(self).toOpaque()) else { Log.add("input lock did not start: the keyboard of the Mac works in this session"); return }
        self.tap = tap
        source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        escapeDown = nil
        Log.add("input lock on")
    }

    func stop() {
        guard let tap else { return }
        CGEvent.tapEnable(tap: tap, enable: false)
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        self.tap = nil
        source = nil
        Log.add("input lock off")
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return Unmanaged.passUnretained(event)
        }
        // 0: from a real device. Any other: a program made it.
        guard event.getIntegerValueField(.eventSourceUnixProcessID) == 0 else { return Unmanaged.passUnretained(event) }
        if type == .keyDown, event.getIntegerValueField(.keyboardEventKeycode) == 53 {
            // The key repeats while it is held.
            if let since = escapeDown { if Date().timeIntervalSince(since) >= 2 { escapeDown = nil; onExit?() } } else { escapeDown = Date() }
        } else if type == .keyUp || type == .keyDown {
            escapeDown = nil
        }
        // Only a key or a click: the system makes pointer events of its own when the displays change.
        let deliberate = type == .keyDown || type == .leftMouseDown || type == .rightMouseDown
        if deliberate, Date().timeIntervalSince(lastHint) > 1 { lastHint = Date(); onInput?() }
        return nil
    }
}
