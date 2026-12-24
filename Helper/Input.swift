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

    static func mouse(_ button: MouseButton, down: Bool) {
        if down {
            // The click state makes two fast clicks a double-click.
            clickCount = button == lastButton && Date().timeIntervalSince(lastDown) < 0.35 ? clickCount + 1 : 1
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
    }

    static func scroll(dx: Int16, dy: Int16) {
        CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: Int32(dy), wheel2: Int32(dx), wheel3: 0)?
            .post(tap: .cghidEventTap)
    }

    static func type(_ text: String) {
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
        guard let event = CGEvent(keyboardEventSource: nil, virtualKey: stroke.code, keyDown: down) else { return }
        event.flags = flags
        event.post(tap: .cghidEventTap)
    }
}
