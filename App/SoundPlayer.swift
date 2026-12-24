import AVFoundation
import WingdeeKit

/// Plays the sound of the Mac in a Mac screen session.
final class SoundPlayer {
    /// The microphone of the phone has the audio session (talk or dictation). The Mac sound waits, so the session of the microphone is not changed under it.
    nonisolated(unsafe) static var micBusy = false

    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    private var format: AVAudioFormat?
    private var decoder: SoundDecoder?
    private var failed = Date.distantPast
    /// Frames given to the player and not played yet.
    private var queued = 0
    var muted = false { didSet { if muted { stop() } } }

    init() { engine.attach(node) }

    func play(_ packet: SoundPacket) {
        guard !muted else { return }
        if decoder?.format.sampleRate != Double(packet.rate) { decoder = SoundDecoder(rate: Double(packet.rate)) }
        // Decode also when the packet is not played: the decoder needs every packet in order.
        guard let decoder, let buffer = decoder.decode(packet.data) else { return }
        // After a talk the audio session is the one of the microphone: forget the format, so the next packet sets playback again.
        guard !Self.micBusy else { format = nil; return }
        if format?.sampleRate != Double(packet.rate) || !engine.isRunning {
            // A phone call can hold the audio session. Not a new try for each packet.
            guard Date().timeIntervalSince(failed) > 2 else { return }
            guard start(rate: Double(packet.rate)) else { failed = Date(); return }
        }
        let frames = Int(buffer.frameLength)
        // More than a quarter second in the queue: the network gave a burst. Drop, so the sound does not fall behind the picture.
        guard let format, queued < Int(format.sampleRate) / 4 else { return }
        queued += frames
        // A stop also ends the buffers in the queue, after the count was set to 0.
        node.scheduleBuffer(buffer) { [weak self] in DispatchQueue.main.async { if let self { self.queued = max(0, self.queued - frames) } } }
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
