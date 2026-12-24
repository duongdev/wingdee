import AVFoundation
import WingdeeKit

/// Captures the phone microphone as 16 kHz mono Int16 and hands it out in datagram-size parts.
final class Mic {
    private let engine = AVAudioEngine()
    private let target = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16000, channels: 1, interleaved: true)!
    private var running = false
    private var wanted = false

    /// `failed` runs on the main queue when the microphone cannot start, for example with no permission.
    func start(send: @escaping (Data) -> Void, failed: @escaping () -> Void) {
        wanted = true
        guard !running else { return }
        AVAudioApplication.requestRecordPermission { [weak self] granted in
            DispatchQueue.main.async {
                // The answer can come after the user released the button.
                guard let self, self.wanted else { return }
                if !granted || !self.begin(send) { failed() }
            }
        }
    }

    private func begin(_ send: @escaping (Data) -> Void) -> Bool {
        guard !running else { return true }
        // Voice processing keeps the near voice and cuts far sound, such as the Mac speakers. If the phone refuses it, record plain.
        let opened = open(voiceProcessing: true, send) || open(voiceProcessing: false, send)
        if !opened { SoundPlayer.micBusy = false }
        return opened
    }

    private func open(voiceProcessing: Bool, _ send: @escaping (Data) -> Void) -> Bool {
        let session = AVAudioSession.sharedInstance()
        SoundPlayer.micBusy = true
        do {
            if voiceProcessing {
                try session.setCategory(.playAndRecord, mode: .voiceChat)
            } else {
                try session.setCategory(.record, mode: .default)
            }
            // A recording session mutes haptics by default; the hold buttons need them.
            try session.setAllowHapticsAndSystemSoundsDuringRecording(true)
            try session.setActive(true)
            try engine.inputNode.setVoiceProcessingEnabled(voiceProcessing)
        } catch {
            Log.add("microphone setup failed (voice processing \(voiceProcessing)): \(error.localizedDescription)")
            return false
        }
        let input = engine.inputNode
        let source = input.outputFormat(forBus: 0)
        guard source.sampleRate > 0, let converter = AVAudioConverter(from: source, to: target) else { return false }
        input.installTap(onBus: 0, bufferSize: 1024, format: source) { [target] buffer, _ in
            let level = buffer.level
            DispatchQueue.main.async { MicLevel.shared.push(level) }
            let capacity = AVAudioFrameCount(Double(buffer.frameLength) * target.sampleRate / source.sampleRate) + 16
            guard let out = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else { return }
            var fed = false
            converter.convert(to: out, error: nil) { _, status in
                if fed { status.pointee = .noDataNow; return nil }
                fed = true
                status.pointee = .haveData
                return buffer
            }
            guard out.frameLength > 0, let samples = out.int16ChannelData?[0] else { return }
            let data = Data(bytes: samples, count: Int(out.frameLength) * 2)
            // 1200 bytes stays below the Wi-Fi packet size.
            DispatchQueue.main.async {
                for start in stride(from: 0, to: data.count, by: 1200) {
                    send(data.subdata(in: start..<min(start + 1200, data.count)))
                }
            }
        }
        do {
            try engine.start()
            running = true
            Log.add("microphone on, voice processing \(voiceProcessing), \(Int(source.sampleRate)) Hz, \(source.channelCount) ch")
        } catch {
            Log.add("microphone start failed (voice processing \(voiceProcessing)): \(error.localizedDescription)")
            input.removeTap(onBus: 0)
        }
        return running
    }

    func stop() {
        wanted = false
        SoundPlayer.micBusy = false
        guard running else { return }
        running = false
        MicLevel.shared.clear()
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
