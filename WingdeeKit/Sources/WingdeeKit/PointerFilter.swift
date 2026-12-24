import Foundation

/// Steadies one axis of wrist rotation (radians per second) for a shaky hand.
/// Slow motion gets strong smoothing and less gain, so tremor does not move the cursor; fast motion passes with little delay.
public struct PointerFilter {
    /// 0 is off, 1 is the strongest.
    public var strength: Double
    private var smoothed = 0.0

    public init(strength: Double) { self.strength = strength }

    public mutating func filter(_ rate: Double, dt: Double) -> Double {
        guard strength > 0, dt > 0 else { return rate }
        // Low-pass filter. The cutoff rises with speed: tremor is small and fast, a wanted move is large.
        let cutoff = (4 - 3.4 * strength) + 12 * abs(rate)
        let alpha = 1 / (1 + 1 / (2 * .pi * cutoff * dt))
        smoothed += alpha * (rate - smoothed)
        // Precision curve: near zero speed the cursor moves less than the wrist.
        let speed = abs(smoothed)
        return smoothed * speed / (speed + 0.12 * strength)
    }
}
