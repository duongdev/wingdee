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

    /// Starts or stops mirroring to the Apple TV with this name. Calls back on the main queue with success.
    static func toggle(target: String, on: Bool, done: @escaping (Bool) -> Void) {
        let previous = NSWorkspace.shared.frontmostApplication
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Displays-Settings.extension")!)
        DispatchQueue.global(qos: .userInitiated).async {
            let ok = run(target: target, on: on)
            DispatchQueue.main.async {
                // Do not quit Settings: a quit right after the press stops the connection.
                NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.systempreferences").first?.hide()
                previous?.activate()
                done(ok)
            }
        }
    }

    private static func run(target: String, on: Bool) -> Bool {
        var settings: NSRunningApplication?
        for _ in 0..<40 where settings == nil {
            settings = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.systempreferences").first
            if settings == nil { usleep(100_000) }
        }
        guard let settings else { return false }
        // Settings finds AirPlay displays only while it is the front app.
        DispatchQueue.main.sync { _ = settings.activate() }
        let app = AXUIElementCreateApplication(settings.processIdentifier)
        // A press on a menu button does not return until the menu closes.
        AXUIElementSetMessagingTimeout(app, 1)

        // The menu content is fixed when it opens, and discovery can be late: open it again until the TV is there.
        for _ in 0..<14 {
            usleep(500_000)
            guard let add = find(app, where: { role($0) == "AXMenuButton" && (attr($0, kAXIdentifierAttribute) as String?) == "plus" }) else { continue }
            AXUIElementPerformAction(add, kAXPressAction as CFString)
            usleep(300_000)
            let item = find(app) { element in
                guard role(element) == "AXMenuItem", let title: String = attr(element, kAXTitleAttribute) else { return false }
                return title.compare(target, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
            }
            if let item {
                let connected = !((attr(item, "AXMenuItemMarkChar") as String?) ?? "").isEmpty
                if connected == on {
                    closeMenus(app)
                } else {
                    AXUIElementPerformAction(item, kAXPressAction as CFString)
                    // Give the connection time before Settings is hidden.
                    sleep(2)
                }
                return true
            }
            closeMenus(app)
        }
        return false
    }

    private static func closeMenus(_ app: AXUIElement) {
        if let menu = find(app, where: { role($0) == "AXMenu" }) { AXUIElementPerformAction(menu, kAXCancelAction as CFString) }
    }
}
