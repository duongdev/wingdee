import CoreGraphics
import Foundation
func mouseFlags() -> UInt64 { CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: CGEvent(source: nil)!.location, mouseButton: .left)!.flags.rawValue & 0xFF0000 }
print("before", String(mouseFlags(), radix: 16), String(CGEventSource.flagsState(.combinedSessionState).rawValue & 0xFF0000, radix: 16))
for down in [true, false] {
    let e = CGEvent(keyboardEventSource: nil, virtualKey: 80, keyDown: down)!  // F19
    e.flags = .maskControl
    e.post(tap: .cghidEventTap)
}
usleep(300_000)
print("after ctrl+F19", String(mouseFlags(), radix: 16), String(CGEventSource.flagsState(.combinedSessionState).rawValue & 0xFF0000, radix: 16))
sleep(2)
print("2 s later", String(mouseFlags(), radix: 16), String(CGEventSource.flagsState(.combinedSessionState).rawValue & 0xFF0000, radix: 16))
// the fix to try: a flags-changed event with no flags
let f = CGEvent(source: nil)!; f.type = .flagsChanged; f.flags = []; f.post(tap: .cghidEventTap)
usleep(300_000)
print("after clear", String(mouseFlags(), radix: 16), String(CGEventSource.flagsState(.combinedSessionState).rawValue & 0xFF0000, radix: 16))
