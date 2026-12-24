import AppKit
import Carbon
import CoreGraphics
import Foundation
import WingdeeKit

/// Posts mouse and keyboard events. Needs the Accessibility permission.
enum Input {
    private static var held: MouseButton?
    private static var lastDown = Date.distantPast
    private static var clickCount: Int64 = 1
    private static var lastButton = MouseButton.left

    private static var location: CGPoint { CGEvent(source: nil)?.location ?? .zero }

    static func move(dx: Int16, dy: Int16) {
        var bounds = CGRect.null
        // shortcut: 16 displays at most.
        var displays = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        CGGetActiveDisplayList(16, &displays, &count)
        for display in displays.prefix(Int(count)) { bounds = bounds.union(CGDisplayBounds(display)) }
        let from = location
        let to = CGPoint(
            x: min(max(from.x + CGFloat(dx), bounds.minX), bounds.maxX - 1),
            y: min(max(from.y + CGFloat(dy), bounds.minY), bounds.maxY - 1))
        let type: CGEventType = held == .left ? .leftMouseDragged : held == .right ? .rightMouseDragged : .mouseMoved
        guard let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: to, mouseButton: held == .right ? .right : .left) else { return }
        event.setIntegerValueField(.mouseEventDeltaX, value: Int64(dx))
        event.setIntegerValueField(.mouseEventDeltaY, value: Int64(dy))
        event.post(tap: .cghidEventTap)
    }

    static func mouse(_ button: MouseButton, down: Bool, single: Bool = false) {
        if down {
            // The click state makes two fast clicks a double-click.
            clickCount = !single && button == lastButton && Date().timeIntervalSince(lastDown) < 0.35 ? clickCount + 1 : 1
            lastButton = button
            lastDown = Date()
            held = button
        } else {
            held = nil
        }
        let type: CGEventType = switch (button, down) {
        case (.left, true): .leftMouseDown
        case (.left, false): .leftMouseUp
        case (.right, true): .rightMouseDown
        case (.right, false): .rightMouseUp
        }
        guard let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: location, mouseButton: button == .left ? .left : .right) else { return }
        event.setIntegerValueField(.mouseEventClickState, value: clickCount)
        event.post(tap: .cghidEventTap)
    }

    static func releaseAll() {
        if let held { mouse(held, down: false) }
        if magnifying { magnify(0, phase: 4) }
        scrollPhase(.ended); scrollPhase(.glideEnded)
    }

    private static var magnifying = false

    /// The zoom gesture of a real trackpad, so apps zoom smoothly at the cursor. Not public API: a gesture event (type 29) with the fields other tools use for it.
    static func magnify(_ amount: Double, phase: Int) {
        guard [1, 2, 4].contains(phase), let event = CGEvent(source: nil), let type = CGEventType(rawValue: 29),
              let kind = CGEventField(rawValue: 110), let phaseField = CGEventField(rawValue: 132), let value = CGEventField(rawValue: 113) else { return }
        // A change or an end with no begin confuses apps.
        guard phase == 1 || magnifying else { return }
        magnifying = phase != 4
        event.type = type
        event.setIntegerValueField(kind, value: 8)
        event.setIntegerValueField(phaseField, value: Int64(phase))
        event.setDoubleValueField(value, value: min(max(amount, -1), 1))
        event.post(tap: .cgSessionEventTap)
    }

    private enum Scrolling { case none, touch, glide }
    private static var scrolling = Scrolling.none

    static func scroll(dx: Int16, dy: Int16) {
        switch scrolling {
        case .none: postScroll(dx, dy, phase: 0, momentum: 0)
        case .touch: postScroll(dx, dy, phase: 2, momentum: 0)
        case .glide: postScroll(dx, dy, phase: 0, momentum: 2)
        }
    }

    static func scrollPhase(_ phase: ScrollPhase) {
        switch phase {
        case .began:
            scrollPhase(scrolling == .touch ? .ended : .glideEnded)
            scrolling = .touch
            postScroll(0, 0, phase: 1, momentum: 0)
        case .ended:
            guard scrolling == .touch else { return }
            scrolling = .none
            postScroll(0, 0, phase: 4, momentum: 0)
        case .glideBegan:
            scrollPhase(.ended)
            scrolling = .glide
            postScroll(0, 0, phase: 0, momentum: 1)
        case .glideEnded:
            guard scrolling == .glide else { return }
            scrolling = .none
            postScroll(0, 0, phase: 0, momentum: 3)
        }
    }

    /// The phase values are those of a trackpad. Apps use them for the swipe between pages and the bounce at the end of a list.
    private static func postScroll(_ dx: Int16, _ dy: Int16, phase: Int64, momentum: Int64) {
        guard let event = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: Int32(dy), wheel2: Int32(dx), wheel3: 0) else { return }
        event.setIntegerValueField(.scrollWheelEventScrollPhase, value: phase)
        event.setIntegerValueField(.scrollWheelEventMomentumPhase, value: momentum)
        event.post(tap: .cghidEventTap)
        // A trackpad also sends a gesture event with each scroll event while the fingers are down. Not public API.
        if phase != 0 { gesture(6, phase: phase, x: Double(dx) * 1.67, y: Double(dy) * 1.67) }
    }

    /// A gesture event (type 29). Kind 6 is scroll, 22 is smart zoom. Not public API.
    static func gesture(_ kind: Int64, phase: Int64? = nil, x: Double = 0, y: Double = 0) {
        guard let event = CGEvent(source: nil), let type = CGEventType(rawValue: 29), let kindField = CGEventField(rawValue: 110),
              let phaseField = CGEventField(rawValue: 132), let xField = CGEventField(rawValue: 116), let yField = CGEventField(rawValue: 119) else { return }
        event.type = type
        event.setIntegerValueField(kindField, value: kind)
        if let phase {
            event.setIntegerValueField(phaseField, value: phase)
            event.setDoubleValueField(xField, value: x)
            event.setDoubleValueField(yField, value: y)
        }
        event.post(tap: .cgSessionEventTap)
    }

    private static var savedSource: TISInputSource?
    private static var restoreSource: DispatchWorkItem?

    /// An input method on the Mac (Vietnamese Telex, Pinyin) reads typed text as keys and changes it: "want" becomes "ưant".
    /// The text from the phone is final already. So while it is typed, the Mac uses its plain keyboard layout, and gets its input method back after.
    private static func bypassInputMethod() {
        restoreSource?.cancel()
        if savedSource == nil,
           let current = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
           let kind = TISGetInputSourceProperty(current, kTISPropertyInputSourceType),
           Unmanaged<CFString>.fromOpaque(kind).takeUnretainedValue() != kTISTypeKeyboardLayout,
           let plain = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue() {
            savedSource = current
            TISSelectInputSource(plain)
            // The front app needs a moment to see the change. Waiting here keeps text and keys in order.
            usleep(60_000)
        }
        guard savedSource != nil else { return }
        // Not after each letter: a phrase or fast typing is one change there and one change back.
        let work = DispatchWorkItem { restoreInputMethod() }
        restoreSource = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
    }

    /// Also called when the helper quits, so a quit just after typed text does not leave the Mac on the plain layout.
    static func restoreInputMethod() {
        if let source = savedSource { TISSelectInputSource(source) }
        savedSource = nil
    }

    static func type(_ text: String) {
        bypassInputMethod()
        // One event carries at most 20 UTF-16 units. Cut between characters, never inside an emoji.
        var chunks: [[UniChar]] = [[]]
        for character in text {
            let units = Array(String(character).utf16)
            if chunks[chunks.count - 1].count + units.count > 20 { chunks.append([]) }
            chunks[chunks.count - 1] += units
        }
        for chunk in chunks where !chunk.isEmpty {
            for down in [true, false] {
                guard let event = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: down) else { continue }
                event.flags = []
                event.keyboardSetUnicodeString(stringLength: chunk.count, unicodeString: chunk)
                event.post(tap: .cghidEventTap)
            }
        }
    }

    /// The NX_KEYTYPE numbers of the media keys (IOKit, ev_keymap.h).
    private static let mediaKeys: [SystemKey: Int] = [
        .volumeUp: 0, .volumeDown: 1, .brightnessUp: 2, .brightnessDown: 3, .mute: 7, .playPause: 16, .next: 17, .previous: 18,
    ]

    /// Opens or closes Notification Centre with a click on the clock in the menu bar. The edge swipe of a real trackpad cannot be sent as an event.
    private static func toggleNotifications() {
        let old = location, bounds = CGDisplayBounds(CGMainDisplayID())
        let clock = CGPoint(x: bounds.maxX - 30, y: bounds.minY + 12)
        for type in [CGEventType.leftMouseDown, .leftMouseUp] {
            guard let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: clock, mouseButton: .left) else { return }
            event.flags = []
            event.post(tap: .cghidEventTap)
        }
        // After the click is delivered, the cursor goes back to its place.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { CGWarpMouseCursorPosition(old) }
    }

    static func system(_ key: SystemKey) {
        if key == .notifications { toggleNotifications(); return }
        guard let code = mediaKeys[key] else {
            // Only the display: the Mac stays awake, so the phone can wake the display with a move.
            let sleep = Process()
            sleep.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
            sleep.arguments = ["displaysleepnow"]
            try? sleep.run()
            return
        }
        // A media key is a system event of subtype 8: the key in the high word, then down (0xA) or up (0xB).
        for state in [0xA, 0xB] {
            NSEvent.otherEvent(
                with: .systemDefined, location: .zero, modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(state << 8)), timestamp: 0,
                windowNumber: 0, context: nil, subtype: 8, data1: (code << 16) | (state << 8), data2: -1
            )?.cgEvent?.post(tap: .cghidEventTap)
        }
    }

    static func key(_ stroke: KeyStroke) {
        key(stroke, down: true)
        key(stroke, down: false)
    }

    static func key(_ stroke: KeyStroke, down: Bool) {
        var flags: CGEventFlags = []
        if stroke.modifiers.contains(.command) { flags.insert(.maskCommand) }
        if stroke.modifiers.contains(.shift) { flags.insert(.maskShift) }
        if stroke.modifiers.contains(.option) { flags.insert(.maskAlternate) }
        if stroke.modifiers.contains(.control) { flags.insert(.maskControl) }
        // A real arrow key has these two flags. The Mission Control shortcuts need them.
        if (123...126).contains(stroke.code) { flags.formUnion([.maskSecondaryFn, .maskNumericPad]) }
        guard let event = CGEvent(keyboardEventSource: nil, virtualKey: stroke.code, keyDown: down) else { return }
        event.flags = flags
        event.post(tap: .cghidEventTap)
        // The system keeps the modifiers of the last key event for the events that follow: after ctrl+arrow, each click was a ctrl-click, which is a right click.
        if !down, !stroke.modifiers.isEmpty, let clear = CGEvent(source: nil) {
            clear.type = .flagsChanged
            clear.flags = []
            clear.post(tap: .cghidEventTap)
        }
    }
}
