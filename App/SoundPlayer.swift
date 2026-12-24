import AVFoundation
import WingdeeKit

/// Plays the sound of the Mac in a Mac screen session.
final class SoundPlayer {
    /// The microphone of the phone has the audio session (talk or dictation). The Mac sound waits, so the session of the microphone is not changed under it.
    nonisolated(unsafe) static var micBusy = false

    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    private var format: AVAudioFormat?
    /// Frames given to the player and not played yet.
    private var queued = 0
    var muted = false { didSet { if muted { stop() } } }

    init() { engine.attach(node) }

    func play(_ packet: SoundPacket) {
        guard !muted, !Self.micBusy else { return }
        if format?.sampleRate != Double(packet.rate) || !engine.isRunning { guard start(rate: Double(packet.rate)) else { return } }
        let frames = packet.samples.count / 4
        // More than a quarter second in the queue: the network gave a burst. Drop, so the sound does not fall behind the picture.
        guard let format, frames > 0, queued < Int(format.sampleRate) / 4, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)),
              let left = buffer.floatChannelData?[0], let right = buffer.floatChannelData?[1] else { return }
        buffer.frameLength = AVAudioFrameCount(frames)
        packet.samples.withUnsafeBytes { raw in
            for frame in 0..<frames {
                left[frame] = Float(raw.loadUnaligned(fromByteOffset: frame * 4, as: Int16.self)) / 32768
                right[frame] = Float(raw.loadUnaligned(fromByteOffset: frame * 4 + 2, as: Int16.self)) / 32768
            }
        }
        queued += frames
        node.scheduleBuffer(buffer) { [weak self] in DispatchQueue.main.async { self?.queued -= frames } }
    }

    private func start(rate: Double) -> Bool {
        guard let made = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2) else { return false }
        do {
            // Playback: the sound also plays with the silent switch on, as a video does.
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
            engine.stop()
            engine.connect(node, to: engine.mainMixerNode, format: made)
            try engine.start()
        } catch {
            Log.add("Mac sound did not start: \(error.localizedDescription)")
            return false
        }
        format = made
        queued = 0
        node.play()
        Log.add("Mac sound on, \(Int(rate)) Hz")
        return true
    }

    func stop() {
        guard engine.isRunning else { return }
        node.stop()
        engine.stop()
        queued = 0
        if !Self.micBusy { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
    }
}
