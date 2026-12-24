import CoreMotion
import SwiftUI

/// Pointer mode: a turn of the wrist moves the cursor, like a TV remote. Runs only while the clutch is held.
final class Pointer: ObservableObject {
    /// Last motion, for the ring on screen. Unit: points of dot travel.
    @Published var dot = CGSize.zero
    private let motion = CMMotionManager()
    private var lastTime: TimeInterval?

    var available: Bool { motion.isDeviceMotionAvailable }

    func start(remote: Remote) {
        guard available, !motion.isDeviceMotionActive else { return }
        lastTime = nil
        motion.deviceMotionUpdateInterval = 1.0 / 100
        motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
            guard let self, let data else { return }
            defer { self.lastTime = data.timestamp }
            guard let last = self.lastTime else { return }
            let dt = data.timestamp - last
            let r = data.rotationRate, g = data.gravity
            // Turn about the vertical axis (left and right) and about the phone's short axis (up and down).
            var yaw = r.x * g.x + r.y * g.y + r.z * g.z
            var pitch = -r.x
            // Hand tremor is below this rate.
            if abs(yaw) < 0.02 { yaw = 0 }
            if abs(pitch) < 0.02 { pitch = 0 }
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
        dot = .zero
    }
}
