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
    init?(points: CGSize) {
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
        settings.modes = [CGVirtualDisplayMode(width: UInt(width), height: UInt(height), refreshRate: 60)]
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
        if CGCompleteDisplayConfiguration(config, .forAppOnly) == .success { mirrored = Array(others) } else { Log.add("the displays did not mirror the virtual display") }
    }

    deinit {
        guard !mirrored.isEmpty else { return }
        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success else { return }
        mirrored.forEach { CGConfigureDisplayMirrorOfDisplay(config, $0, kCGNullDirectDisplay) }
        CGCompleteDisplayConfiguration(config, .forAppOnly)
    }
}
