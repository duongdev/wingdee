import AppKit
import CoreGraphics
import Foundation
import WingdeeKit

/// A display that exists only for a session, with the shape of the phone. The real displays mirror it, so every window is on it.
/// The display goes away when this object goes away. The mirror setting is for this app only: the system undoes it if the helper stops.
final class VirtualDisplay {
    let id: CGDirectDisplayID
    private let display: CGVirtualDisplay
    private var mirrored: [CGDirectDisplayID] = []
    private let width: Int, height: Int

    /// `points` is the size of the Mac desktop. It is drawn at two pixels for each point.
    init?(points: CGSize, refreshRate: Int) {
        let width = Int(points.width), height = Int(points.height)
        let descriptor = CGVirtualDisplayDescriptor()
        descriptor.queue = .main
        descriptor.name = "Wingdee"
        descriptor.maxPixelsWide = UInt32(width * 2)
        descriptor.maxPixelsHigh = UInt32(height * 2)
        // About 110 points for each inch, as a Mac display. Only the shape matters.
        descriptor.sizeInMillimeters = CGSize(width: Double(width) * 0.23, height: Double(height) * 0.23)
        descriptor.productID = 0x5744
        descriptor.vendorID = 0x5744
        descriptor.serialNum = 1
        guard let display = CGVirtualDisplay(descriptor: descriptor) else { return nil }
        let settings = CGVirtualDisplaySettings()
        settings.hiDPI = 1
        settings.modes = [CGVirtualDisplayMode(width: UInt(width), height: UInt(height), refreshRate: CGFloat(refreshRate))]
        guard display.apply(settings), display.displayID != 0 else { Log.add("the virtual display did not start"); return nil }
        self.display = display
        self.width = width; self.height = height
        id = display.displayID
    }

    /// Call when the display is online. Selects the sharp mode and makes the real displays show the same picture.
    func activate() {
        // The system starts in the mode with one pixel for each point.
        let options = [kCGDisplayShowDuplicateLowResolutionModes: true] as CFDictionary
        let modes = CGDisplayCopyAllDisplayModes(id, options) as? [CGDisplayMode] ?? []
        Log.add("virtual display modes: " + modes.map { "\($0.width)x\($0.height)@\($0.pixelWidth)" }.joined(separator: " "))
        // The system adds standard sizes to the list. Only the size the phone asked for has its shape.
        if let sharp = modes.first(where: { $0.width == width && $0.height == height && $0.pixelWidth == width * 2 }) { CGDisplaySetDisplayMode(id, sharp, nil) }

        var count: UInt32 = 0
        var online = [CGDirectDisplayID](repeating: 0, count: 16)
        CGGetOnlineDisplayList(16, &online, &count)
        let others = online.prefix(Int(count)).filter { $0 != id }
        guard !others.isEmpty else { return }
        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success else { return }
        others.forEach { CGConfigureDisplayMirrorOfDisplay(config, $0, id) }
        guard CGCompleteDisplayConfiguration(config, .forAppOnly) == .success else { Log.add("the displays did not mirror the virtual display"); return }
        mirrored = Array(others)
    }

    deinit {
        guard !mirrored.isEmpty else { return }
        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success else { return }
        mirrored.forEach { CGConfigureDisplayMirrorOfDisplay(config, $0, kCGNullDirectDisplay) }
        CGCompleteDisplayConfiguration(config, .forAppOnly)
    }
}

/// Privacy screen: the real displays are dark in a session, so a person near the Mac does not see it.
/// The system does not undo a brightness change, so the old values are on disk until they are put back. The helper also puts them back at its start.
enum Brightness {
    private static let key = "privacyBrightness"
    private typealias Get = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias Set = @convention(c) (CGDirectDisplayID, Float) -> Int32
    // No public call sets the brightness of a display. This one is what the brightness keys use.
    private static let library = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW)
    private static let get = dlsym(library, "DisplayServicesGetBrightness").map { unsafeBitCast($0, to: Get.self) }
    private static let set = dlsym(library, "DisplayServicesSetBrightness").map { unsafeBitCast($0, to: Set.self) }

    /// Every real display that is on, in a session with or without a virtual display.
    static var on: Bool { UserDefaults.standard.object(forKey: "privacyScreen") as? Bool ?? true }

    static func dimAll(except virtual: CGDirectDisplayID?) {
        guard on else { return }
        var count: UInt32 = 0
        var online = [CGDirectDisplayID](repeating: 0, count: 16)
        CGGetOnlineDisplayList(16, &online, &count)
        dim(online.prefix(Int(count)).filter { $0 != virtual })
    }

    private static func dim(_ displays: [CGDirectDisplayID]) {
        guard let get, let set else { Log.add("no brightness control on this macOS: the displays stay lit"); return }
        // Values from a session that did not end stay: they are the real ones, and the display is at 0 now.
        var saved = UserDefaults.standard.dictionary(forKey: key) as? [String: Double] ?? [:]
        for display in displays {
            var value: Float = 0
            // A monitor that does not take the call stays lit.
            guard get(display, &value) == 0 else { Log.add("display \(display) has no brightness control: it stays lit"); continue }
            if saved["\(display)"] == nil { saved["\(display)"] = Double(value) }
            UserDefaults.standard.set(saved, forKey: key)
            if set(display, 0) != 0 { Log.add("display \(display) did not go dark") }
        }
        // A display that wakes, and automatic brightness, raise the value again. Seen: 0.04 after a start at the lock screen.
        if keeper == nil {
            keeper = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
                guard !peeking, let saved = UserDefaults.standard.dictionary(forKey: key) as? [String: Double] else { return }
                for display in saved.keys {
                    var value: Float = 0
                    if let id = CGDirectDisplayID(display), get(id, &value) == 0, value > 0 { _ = set(id, 0) }
                }
            }
        }
    }

    private static var keeper: Timer?
    private static var peeking = false

    private static var peekEnd: DispatchWorkItem?

    /// A person touched the keyboard of the Mac in a session: light the displays for a moment, so the text on the cover can be read. The cover hides the session.
    @MainActor static func peek() {
        guard let saved = UserDefaults.standard.dictionary(forKey: key) as? [String: Double], !saved.isEmpty, !Cover.windowIDs.isEmpty else { return }
        for display in saved.keys { if let id = CGDirectDisplayID(display) { _ = set?(id, 0.5) } }
        peekEnd?.cancel()
        peeking = true
        let end = DispatchWorkItem {
            peeking = false
            // Still in a session: dark again.
            guard let saved = UserDefaults.standard.dictionary(forKey: key) as? [String: Double] else { return }
            for display in saved.keys { if let id = CGDirectDisplayID(display) { _ = set?(id, 0) } }
        }
        peekEnd = end
        DispatchQueue.main.asyncAfter(deadline: .now() + 4, execute: end)
    }

    static func restore() {
        peekEnd?.cancel()
        peeking = false
        keeper?.invalidate(); keeper = nil
        guard let saved = UserDefaults.standard.dictionary(forKey: key) as? [String: Double], !saved.isEmpty else { return }
        for (display, value) in saved { if let id = CGDirectDisplayID(display) { _ = set?(id, Float(value)) } }
        UserDefaults.standard.removeObject(forKey: key)
        Log.add("display brightness is back")
    }
}

/// Privacy screen, the strong part: a black window over every screen. The capture leaves it out, so the phone gets the desktop and the displays show black at any brightness.
/// The window goes away with the process, so a crash cannot leave the Mac covered.
@MainActor
enum Cover {
    private static var windows: [NSWindow] = []
    private static var watch: NSObjectProtocol?
    static var windowIDs: Set<CGWindowID> { Set(windows.map { CGWindowID($0.windowNumber) }) }

    static func show() {
        guard Brightness.on else { return }
        layout()
        // A display that comes or goes (the virtual display at a change of posture) must not leave a screen open.
        if watch == nil {
            watch = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { if !windows.isEmpty { layout() } }
            }
        }
    }

    static func hide() {
        windows.forEach { $0.orderOut(nil) }
        windows = []
    }

    private static func layout() {
        let screens = NSScreen.screens
        while windows.count > screens.count { windows.removeLast().orderOut(nil) }
        for (index, screen) in screens.enumerated() {
            if index == windows.count {
                let window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
                window.backgroundColor = .black
                window.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
                // The input of the phone must reach what is under it.
                window.ignoresMouseEvents = true
                window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
                window.isReleasedWhenClosed = false
                window.hasShadow = false
                // Not on the phone: the capture leaves this window out.
                let hint = NSTextField(wrappingLabelWithString: "This Mac is in a remote session.\nHold Escape for 2 seconds to end it and lock the Mac.")
                hint.alignment = .center
                hint.textColor = NSColor(white: 1, alpha: 0.6)
                hint.font = .systemFont(ofSize: 15, weight: .medium)
                hint.translatesAutoresizingMaskIntoConstraints = false
                if let content = window.contentView {
                    content.addSubview(hint)
                    NSLayoutConstraint.activate([hint.centerXAnchor.constraint(equalTo: content.centerXAnchor), hint.centerYAnchor.constraint(equalTo: content.centerYAnchor),
                                                 hint.widthAnchor.constraint(lessThanOrEqualTo: content.widthAnchor, multiplier: 0.8)])
                }
                windows.append(window)
            }
            windows[index].setFrame(screen.frame, display: true)
            windows[index].orderFrontRegardless()
        }
    }
}
