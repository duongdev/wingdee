import AVFoundation

/// Captures the phone microphone as 16 kHz mono Int16 and hands it out in datagram-size parts.
final class Mic {
    private let engine = AVAudioEngine()
    private let target = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16000, channels: 1, interleaved: true)!
    private var running = false
    private var wanted = false

    func start(send: @escaping (Data) -> Void) {
        wanted = true
        guard !running else { return }
        AVAudioApplication.requestRecordPermission { [weak self] granted in
            // The answer can come after the user released the button.
            DispatchQueue.main.async { if granted, self?.wanted == true { self?.begin(send) } }
        }
    }

    private func begin(_ send: @escaping (Data) -> Void) {
        guard !running else { return }
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.record, mode: .measurement)
            try session.setActive(true)
        } catch { return }
        let input = engine.inputNode
        let source = input.outputFormat(forBus: 0)
        guard source.sampleRate > 0, let converter = AVAudioConverter(from: source, to: target) else { return }
        input.installTap(onBus: 0, bufferSize: 1024, format: source) { [target] buffer, _ in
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
            for start in stride(from: 0, to: data.count, by: 1200) {
                send(data.subdata(in: start..<min(start + 1200, data.count)))
            }
        }
        do { try engine.start(); running = true } catch { input.removeTap(onBus: 0) }
    }

    func stop() {
        wanted = false
        guard running else { return }
        running = false
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
