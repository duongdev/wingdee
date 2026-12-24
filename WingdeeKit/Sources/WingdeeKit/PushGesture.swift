import Foundation

/// One "push the phone away and stop it suddenly": the push, then the brake against it.
public struct PushEvent: Equatable, Sendable {
    /// Strongest acceleration of the push, in g.
    public var push: Double
    /// Strongest acceleration against the push, in g.
    public var brake: Double
    /// Seconds from the push peak to the brake peak.
    public var gap: Double
    /// Where the push went, seen from the phone: x to its right edge, y to its top edge, z out of the screen. Length 1.
    public var direction: [Double]

    public init(push: Double, brake: Double, gap: Double, direction: [Double] = [0, 0, 0]) {
        self.push = push
        self.brake = brake
        self.gap = gap
        self.direction = direction
    }
}

/// How one person does the gesture. Learned from a few samples, stored as text.
public struct PushProfile: Equatable, Sendable {
    public var push: Double
    public var brake: Double
    public var gap: Double
    /// The way the person pushes, seen from the phone. All zero: any way. A push the other way, such as a pull to the body, is not the gesture.
    public var direction: [Double] = [0, 0, 0]

    /// Used before the person taught the gesture: a clear, sharp push.
    public static let standard = PushProfile(push: 1.2, brake: 1.5, gap: 0.5)
    /// Finds any push with a stop. For the screen where the person teaches the gesture.
    public static let loose = PushProfile(push: 0.5, brake: 0.6, gap: 0.8)

    public init(push: Double, brake: Double, gap: Double) {
        self.push = push
        self.brake = brake
        self.gap = gap
    }

    /// The middle sample for the strength, so one weak or wild try does not set the level. The slowest try, plus half, for the time.
    public init?(samples: [PushEvent]) {
        guard samples.count >= 3 else { return nil }
        func middle(_ values: [Double]) -> Double { values.sorted()[values.count / 2] }
        push = middle(samples.map(\.push))
        brake = middle(samples.map(\.brake))
        gap = min(1, max(0.3, (samples.map(\.gap).max() ?? 0.5) * 1.5))
        let sum = (0..<3).map { axis in samples.reduce(0) { $0 + $1.direction[axis] } / Double(samples.count) }
        let length = sum.reduce(0) { $0 + $1 * $1 }.squareRoot()
        // Samples that point all ways give a short average: then no way is learned.
        if length >= 0.5 { direction = sum.map { $0 / length } }
    }

    public init?(text: String) {
        let parts = text.split(separator: ",").compactMap { Double($0) }
        guard parts.count == 3 || parts.count == 6, parts.prefix(3).allSatisfy({ $0 > 0 }) else { return nil }
        self.init(push: parts[0], brake: parts[1], gap: parts[2])
        if parts.count == 6 { direction = Array(parts[3...]) }
    }

    public var text: String { ([push, brake, gap] + direction).map { "\($0)" }.joined(separator: ",") }
}

/// Finds the gesture in the acceleration of the phone (gravity removed, in g).
public struct PushDetector: Sendable {
    private let pushLevel: Double
    private let brakeLevel: Double
    private let maxGap: Double
    private let wanted: [Double]
    // The push that can still get its brake.
    private var direction: (x: Double, y: Double, z: Double)?
    private var pushPeak = 0.0, pushTime = 0.0
    private var brakePeak = 0.0, brakeTime = 0.0

    /// `strictness`: the part of the person's own strength that a move must reach. Lower finds more, also by mistake.
    public init(profile: PushProfile, strictness: Double = 1) {
        pushLevel = profile.push * strictness
        brakeLevel = profile.brake * strictness
        maxGap = profile.gap
        wanted = profile.direction
    }

    /// Give each sensor sample. Returns the gesture at the moment its brake is over.
    public mutating func feed(x: Double, y: Double, z: Double, time: Double) -> PushEvent? {
        let strength = (x * x + y * y + z * z).squareRoot()
        guard let direction else {
            if strength >= pushLevel { start(x, y, z, strength, time) }
            return nil
        }
        if time - pushTime > maxGap, brakePeak == 0 {
            // No stop came. This was a normal move.
            self.direction = nil
            if strength >= pushLevel { start(x, y, z, strength, time) }
            return nil
        }
        let along = x * direction.x + y * direction.y + z * direction.z
        if brakePeak == 0, along > pushPeak {
            // The push still grows.
            start(x, y, z, strength, time)
            return nil
        }
        let brake = -along
        if brake >= brakeLevel, brake > brakePeak {
            brakePeak = brake
            brakeTime = time
            return nil
        }
        // The brake is past its peak: the gesture is complete.
        guard brakePeak > 0, brake < brakePeak * 0.7 else { return nil }
        let event = PushEvent(push: pushPeak, brake: brakePeak, gap: brakeTime - pushTime, direction: [direction.x, direction.y, direction.z])
        self.direction = nil
        // Within 60 degrees of the learned way. A push the other way is some other move.
        let match = zip(event.direction, wanted).reduce(0) { $0 + $1.0 * $1.1 }
        return wanted.allSatisfy({ $0 == 0 }) || match >= 0.5 ? event : nil
    }

    private mutating func start(_ x: Double, _ y: Double, _ z: Double, _ strength: Double, _ time: Double) {
        direction = (x / strength, y / strength, z / strength)
        pushPeak = strength
        pushTime = time
        brakePeak = 0
    }
}
