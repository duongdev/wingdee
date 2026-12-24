import AppKit
import ApplicationServices

/// Screen mirroring has no public API. This drives System Settings > Displays > Add (+) through Accessibility,
/// the same way as the open-source airplay-screen tool. Tested layout: macOS 27.
enum Cast {
    private static func attr<T>(_ element: AXUIElement, _ name: String) -> T? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value as? T : nil
    }

    private static func find(_ element: AXUIElement, depth: Int = 0, where match: (AXUIElement) -> Bool) -> AXUIElement? {
        if match(element) { return element }
        guard depth < 30, let children: [AXUIElement] = attr(element, kAXChildrenAttribute) else { return nil }
        for child in children {
            if let hit = find(child, depth: depth + 1, where: match) { return hit }
        }
        return nil
    }

    private static func role(_ element: AXUIElement) -> String { attr(element, kAXRoleAttribute) ?? "" }

    /// Makes mirroring to the Apple TV with exactly this name on or off.
    /// Calls back on the main queue with the state read from System Settings, or nil if the TV was not found.
    static func set(_ on: Bool, target: String, done: @escaping (Bool?) -> Void) {
        let previous = NSWorkspace.shared.frontmostApplication
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Displays-Settings.extension")!)
        DispatchQueue.global(qos: .userInitiated).async {
            let state = run(on, target: target)
            DispatchQueue.main.async {
                // Do not quit Settings: a quit right after the press stops the connection.
                NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.systempreferences").first?.hide()
                previous?.activate()
                done(state)
            }
        }
    }

    private static func all(_ element: AXUIElement, depth: Int = 0, where match: (AXUIElement) -> Bool) -> [AXUIElement] {
        var hits = match(element) ? [element] : []
        guard depth < 30, let children: [AXUIElement] = attr(element, kAXChildrenAttribute) else { return hits }
        for child in children { hits += all(child, depth: depth + 1, where: match) }
        return hits
    }

    private static func run(_ on: Bool, target: String) -> Bool? {
        var settings: NSRunningApplication?
        for _ in 0..<40 where settings == nil {
            settings = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.systempreferences").first
            if settings == nil { usleep(100_000) }
        }
        guard let settings else { return nil }
        // Settings finds AirPlay displays only while it is the front app.
        DispatchQueue.main.sync { _ = settings.activate() }
        let app = AXUIElementCreateApplication(settings.processIdentifier)
        // A press on a menu button does not return until the menu closes.
        AXUIElementSetMessagingTimeout(app, 1)

        guard let item = openMenuItem(app, target: target) else { return nil }
        if isMarked(item) == on {
            closeMenus(app)
            return on
        }
        AXUIElementPerformAction(item, kAXPressAction as CFString)
        // Give the connection time, then read the real state: the press can fail.
        sleep(2)
        // The press was sent but the menu cannot be read. Never report "off" without proof:
        // a start reports on, a stop keeps the old state, so the phone can stop again.
        guard let after = openMenuItem(app, target: target) else { return on ? true : nil }
        let state = isMarked(after)
        closeMenus(app)
        return state
    }

    private static func isMarked(_ item: AXUIElement) -> Bool {
        !((attr(item, "AXMenuItemMarkChar") as String?) ?? "").isEmpty
    }

    /// Opens the Add (+) menu and returns the entry for this TV. The menu stays open.
    private static func openMenuItem(_ app: AXUIElement, target: String) -> AXUIElement? {
        // The menu content is fixed when it opens, and discovery can be late: open it again until the TV is there.
        for _ in 0..<14 {
            usleep(500_000)
            guard let add = find(app, where: { role($0) == "AXMenuButton" && (attr($0, kAXIdentifierAttribute) as String?) == "plus" }) else { continue }
            AXUIElementPerformAction(add, kAXPressAction as CFString)
            usleep(300_000)
            let items = all(app) { role($0) == "AXMenuItem" && (attr($0, kAXTitleAttribute) as String?) == target }
            // Two receivers with the same name: the screen must not go to the wrong one.
            if items.count > 1 { closeMenus(app); return nil }
            if let item = items.first { return item }
            closeMenus(app)
        }
        return nil
    }

    private static func closeMenus(_ app: AXUIElement) {
        if let menu = find(app, where: { role($0) == "AXMenu" }) { AXUIElementPerformAction(menu, kAXCancelAction as CFString) }
    }
}
