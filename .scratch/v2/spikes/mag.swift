import AppKit

// A window that logs the magnify events it gets, and a poster that sends synthetic ones to it.
final class V: NSView {
    override var acceptsFirstResponder: Bool { true }
    override func magnify(with e: NSEvent) { print("magnify", e.magnification, "phase", e.phase.rawValue); fflush(stdout) }
}
func post(_ magnification: Double, _ phase: Int64) {
    guard let e = CGEvent(source: nil) else { return }
    e.type = CGEventType(rawValue: 29)!
    e.setIntegerValueField(CGEventField(rawValue: 110)!, value: 8)
    e.setIntegerValueField(CGEventField(rawValue: 132)!, value: phase)
    e.setDoubleValueField(CGEventField(rawValue: 113)!, value: magnification)
    e.post(tap: .cgSessionEventTap)
}
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let w = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 300, height: 200), styleMask: [.titled], backing: .buffered, defer: false)
w.contentView = V()
w.makeKeyAndOrderFront(nil)
app.activate(ignoringOtherApps: true)
DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
    // The gesture goes to the view under the cursor.
    let old = CGEvent(source: nil)!.location
    CGWarpMouseCursorPosition(CGPoint(x: 350, y: NSScreen.main!.frame.height - 300))
    usleep(200_000)
    post(0, 1); post(0.05, 2); post(0.05, 2); post(-0.03, 2); post(0, 4)
    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { CGWarpMouseCursorPosition(old); print("end"); exit(0) }
}
app.run()
