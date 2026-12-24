import AVFoundation
import SwiftUI

/// The last second or so of microphone loudness. Its own object, so only the talk button draws again.
final class MicLevel: ObservableObject {
    static let shared = MicLevel()
    @Published private(set) var samples = [Float](repeating: 0, count: 28)

    /// `level` is 0 (silence) to 1 (loud).
    func push(_ level: Float) {
        samples.removeFirst()
        samples.append(level)
    }

    func clear() { samples = [Float](repeating: 0, count: samples.count) }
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
    @ObservedObject var level: MicLevel

    var body: some View {
        GeometryReader { geo in
            Path { path in
                let samples = level.samples, step = geo.size.width / CGFloat(samples.count - 1)
                // Silence is a low flat line, so the button shows that the microphone is on.
                func y(_ sample: Float) -> CGFloat { geo.size.height * (0.88 - 0.7 * CGFloat(sample)) }
                path.move(to: CGPoint(x: 0, y: geo.size.height))
                path.addLine(to: CGPoint(x: 0, y: y(samples[0])))
                for index in 1..<samples.count {
                    // A curve through the middle points, so the edge is a wave and not a saw.
                    let last = CGPoint(x: CGFloat(index - 1) * step, y: y(samples[index - 1]))
                    let next = CGPoint(x: CGFloat(index) * step, y: y(samples[index]))
                    path.addQuadCurve(to: CGPoint(x: (last.x + next.x) / 2, y: (last.y + next.y) / 2), control: last)
                }
                path.addLine(to: CGPoint(x: geo.size.width, y: y(samples[samples.count - 1])))
                path.addLine(to: CGPoint(x: geo.size.width, y: geo.size.height))
                path.closeSubpath()
            }
            .fill(.black.opacity(0.22))
        }
        .animation(.linear(duration: 0.05), value: level.samples)
    }
}
