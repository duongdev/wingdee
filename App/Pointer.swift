import CoreMotion
import SwiftUI
import WingdeeKit

/// Pointer mode: a turn of the wrist moves the cursor, like a TV remote. Runs only while the clutch is held.
final class Pointer: ObservableObject {
    /// Last motion, for the ring on screen. Unit: points of dot travel.
    @Published var dot = CGSize.zero
    private let motion = CMMotionManager()
    /// For a locked pointer: the phone on a table, screen up or down, does not move the cursor.
    var pauseWhenFlat = false
    private var lastTime: TimeInterval?
    private var steadyX = PointerFilter(strength: 0)
    private var steadyY = PointerFilter(strength: 0)

    var available: Bool { motion.isDeviceMotionAvailable }

    func start(remote: Remote) {
        guard available, !motion.isDeviceMotionActive else { return }
        lastTime = nil
        let strength = UserDefaults.standard.object(forKey: "pointerSteady") as? Double ?? 0.6
        steadyX = PointerFilter(strength: strength)
        steadyY = PointerFilter(strength: strength)
        motion.deviceMotionUpdateInterval = 1.0 / 100
        motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
            guard let self, let data else { return }
            defer { self.lastTime = data.timestamp }
            guard let last = self.lastTime else { return }
            let dt = data.timestamp - last
            let r = data.rotationRate, g = data.gravity
            if self.pauseWhenFlat, abs(g.z) > 0.92 { self.dot = .zero; return }
            // Turn about the vertical axis (left and right) and about the phone's short axis (up and down).
            var yaw = self.steadyX.filter(r.x * g.x + r.y * g.y + r.z * g.z, dt: dt)
            var pitch = self.steadyY.filter(-r.x, dt: dt)
            // Sensor noise is below this rate.
            if abs(yaw) < 0.01 { yaw = 0 }
            if abs(pitch) < 0.01 { pitch = 0 }
            let defaults = UserDefaults.standard
            let gain = defaults.object(forKey: "pointerSpeed") as? Double ?? 2000
            let dx = yaw * dt * gain * (defaults.bool(forKey: "invertPointerX") ? -1 : 1)
            let dy = pitch * dt * gain * (defaults.bool(forKey: "invertPointerY") ? -1 : 1)
            remote.move(dx: dx, dy: dy)
            self.dot = CGSize(width: max(-40, min(40, yaw * 40)), height: max(-40, min(40, pitch * 40)))
        }
    }

    func stop() {
        motion.stopDeviceMotionUpdates()
        pauseWhenFlat = false
        dot = .zero
    }
}
