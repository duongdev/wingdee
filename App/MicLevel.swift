import AVFoundation
import SwiftUI

/// The loudness of the microphone now. Not observed: the wave reads it once for each screen frame.
final class MicLevel {
    static let shared = MicLevel()
    /// 0 (silence) to 1 (loud).
    private(set) var target: Float = 0

    func push(_ level: Float) { target = level }
    func clear() { target = 0 }
}

extension AVAudioPCMBuffer {
    /// Loudness of this buffer, 0 to 1, on a decibel scale so that normal speech fills about half.
    var level: Float {
        guard let data = floatChannelData?[0], frameLength > 0 else { return 0 }
        var sum: Float = 0
        for i in 0..<Int(frameLength) { sum += data[i] * data[i] }
        let decibels = 10 * log10(sum / Float(frameLength) + 1e-9)
        // -55 dB is a quiet room, -10 dB is a loud voice near the phone.
        return min(1, max(0, (decibels + 55) / 45))
    }
}

/// A darker area in the lower part of the talk button. Its top edge is the loudness over time, newest on the right.
struct LevelWave: View {
    let level: MicLevel
    @State private var wave = Wave()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Drawing state. A class and not observed: it changes each frame, inside the drawing.
    private final class Wave {
        // Two more than the points on screen: one leaves on the left while one comes in on the right.
        var samples = [CGFloat](repeating: 0, count: 14)
        var value: CGFloat = 0
        var shifted: Date?
    }

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                // Up fast, down slow, like a level meter: no flicker between syllables.
                let target = CGFloat(level.target)
                wave.value += (target - wave.value) * (target > wave.value ? 0.3 : 0.07)
                // The wave moves left by one point each 0.12 s. `phase` is how far it is between two points, so it moves each frame and not in steps.
                let interval = 0.12
                var shifted = wave.shifted ?? timeline.date
                while timeline.date.timeIntervalSince(shifted) >= interval {
                    wave.samples.removeFirst()
                    wave.samples.append(wave.value)
                    shifted += interval
                }
                wave.shifted = shifted
                wave.samples[wave.samples.count - 1] = wave.value
                if reduceMotion { wave.samples = wave.samples.map { _ in wave.value } }
                let phase = CGFloat(timeline.date.timeIntervalSince(shifted) / interval)
                let step = size.width / CGFloat(wave.samples.count - 3)
                // Silence is a low flat line, so the button shows that the microphone is on.
                func point(_ index: Int) -> CGPoint {
                    CGPoint(x: (CGFloat(index) - 1 - phase) * step, y: size.height * (0.88 - 0.6 * wave.samples[index]))
                }
                var path = Path()
                path.move(to: CGPoint(x: point(0).x, y: size.height))
                path.addLine(to: point(0))
                for index in 1..<wave.samples.count {
                    // A curve through the middle points, so the edge is a wave and not a saw.
                    let last = point(index - 1), next = point(index)
                    path.addQuadCurve(to: CGPoint(x: (last.x + next.x) / 2, y: (last.y + next.y) / 2), control: last)
                }
                let end = point(wave.samples.count - 1)
                path.addLine(to: end)
                path.addLine(to: CGPoint(x: end.x, y: size.height))
                path.closeSubpath()
                context.fill(path, with: .color(.black.opacity(0.22)))
            }
        }
    }
}
