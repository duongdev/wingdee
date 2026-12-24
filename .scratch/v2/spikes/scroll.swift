import AppKit

final class V: NSView {
    override var acceptsFirstResponder: Bool { true }
    override func scrollWheel(with e: NSEvent) { print("scroll dy", e.scrollingDeltaY, "precise", e.hasPreciseScrollingDeltas, "phase", e.phase.rawValue, "momentum", e.momentumPhase.rawValue); fflush(stdout) }
    override func smartMagnify(with e: NSEvent) { print("smartMagnify"); fflush(stdout) }
}
func scroll(_ dy: Int32, phase: Int64, momentum: Int64) {
    guard let e = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: dy, wheel2: 0, wheel3: 0) else { return }
    e.setIntegerValueField(.scrollWheelEventScrollPhase, value: phase)
    e.setIntegerValueField(.scrollWheelEventMomentumPhase, value: momentum)
    e.post(tap: .cgSessionEventTap)
    guard phase != 0, let g = CGEvent(source: nil) else { return }
    g.type = CGEventType(rawValue: 29)!
    g.setIntegerValueField(CGEventField(rawValue: 110)!, value: 6)
    g.setDoubleValueField(CGEventField(rawValue: 119)!, value: Double(dy) * 1.67)
    g.setIntegerValueField(CGEventField(rawValue: 132)!, value: phase)
    g.post(tap: .cgSessionEventTap)
}
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let w = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 300, height: 200), styleMask: [.titled], backing: .buffered, defer: false)
w.contentView = V()
w.makeKeyAndOrderFront(nil)
app.activate(ignoringOtherApps: true)
DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
    let old = CGEvent(source: nil)!.location
    CGWarpMouseCursorPosition(CGPoint(x: 350, y: NSScreen.main!.frame.height - 300))
    usleep(200_000)
    scroll(0, phase: 1, momentum: 0); scroll(12, phase: 2, momentum: 0); scroll(0, phase: 4, momentum: 0)
    scroll(0, phase: 0, momentum: 1); scroll(6, phase: 0, momentum: 2); scroll(0, phase: 0, momentum: 3)
    let z = CGEvent(source: nil)!; z.type = CGEventType(rawValue: 29)!; z.setIntegerValueField(CGEventField(rawValue: 110)!, value: 22); z.post(tap: .cgSessionEventTap)
    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { CGWarpMouseCursorPosition(old); print("end"); exit(0) }
}
app.run()
