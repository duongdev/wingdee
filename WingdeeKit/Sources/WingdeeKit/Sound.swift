import AVFAudio

/// The sound of the Mac is AAC on the wire: about 128 kbit/s in place of 1.5 Mbit/s, so it also fits a slow path.
public enum SoundCodec {
    static func aac(rate: Double) -> AVAudioFormat? {
        AVAudioFormat(settings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: rate, AVNumberOfChannelsKey: 2])
    }

    /// Runs the converter with one input buffer and gives it no more after that.
    static func once(_ buffer: AVAudioBuffer) -> AVAudioConverterInputBlock {
        nonisolated(unsafe) var fed = false
        nonisolated(unsafe) let buffer = buffer
        return { _, status in
            if fed { status.pointee = .noDataNow; return nil }
            fed = true
            status.pointee = .haveData
            return buffer
        }
    }
}

/// Mac side. Not safe for two threads at one time: the audio thread owns it.
public final class SoundEncoder {
    private let pcm: AVAudioFormat
    private let aac: AVAudioFormat
    private let converter: AVAudioConverter

    public init?(rate: Double) {
        guard let pcm = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2), let aac = SoundCodec.aac(rate: rate),
              let converter = AVAudioConverter(from: pcm, to: aac) else { return nil }
        converter.bitRate = 128_000
        self.pcm = pcm; self.aac = aac; self.converter = converter
    }

    /// `fill` writes the left and the right samples. Returns the AAC packets that are complete now: none, one or more.
    public func encode(frames: Int, fill: (UnsafeMutablePointer<Float>, UnsafeMutablePointer<Float>) -> Void) -> [Data] {
        guard frames > 0, let input = AVAudioPCMBuffer(pcmFormat: pcm, frameCapacity: AVAudioFrameCount(frames)),
              let left = input.floatChannelData?[0], let right = input.floatChannelData?[1] else { return [] }
        fill(left, right)
        input.frameLength = AVAudioFrameCount(frames)
        let feed = SoundCodec.once(input)
        var packets: [Data] = []
        while true {
            let out = AVAudioCompressedBuffer(format: aac, packetCapacity: 8, maximumPacketSize: converter.maximumOutputPacketSize)
            let status = converter.convert(to: out, error: nil, withInputFrom: feed)
            if let descriptions = out.packetDescriptions {
                for index in 0..<Int(out.packetCount) {
                    let packet = descriptions[index]
                    packets.append(Data(bytes: out.data + Int(packet.mStartOffset), count: Int(packet.mDataByteSize)))
                }
            }
            if status != .haveData || out.packetCount == 0 { break }
        }
        return packets
    }
}

/// Phone side.
public final class SoundDecoder {
    public let format: AVAudioFormat
    private let aac: AVAudioFormat
    private let converter: AVAudioConverter

    public init?(rate: Double) {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2), let aac = SoundCodec.aac(rate: rate),
              let converter = AVAudioConverter(from: aac, to: format) else { return nil }
        self.format = format; self.aac = aac; self.converter = converter
    }

    /// One AAC packet in. Nil when it gives no sound: the first packets of a stream, or bytes that are not AAC.
    public func decode(_ packet: Data) -> AVAudioPCMBuffer? {
        guard !packet.isEmpty, packet.count <= 8192, let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4096) else { return nil }
        let input = AVAudioCompressedBuffer(format: aac, packetCapacity: 1, maximumPacketSize: packet.count)
        packet.copyBytes(to: input.data.assumingMemoryBound(to: UInt8.self), count: packet.count)
        input.byteLength = UInt32(packet.count)
        input.packetCount = 1
        input.packetDescriptions?.pointee = AudioStreamPacketDescription(mStartOffset: 0, mVariableFramesInPacket: 0, mDataByteSize: UInt32(packet.count))
        let status = converter.convert(to: out, error: nil, withInputFrom: SoundCodec.once(input))
        if status == .error { converter.reset() }
        return out.frameLength > 0 ? out : nil
    }
}

/// Selects the bit rate and the frame rate of the picture from how late the phone is. One value for each session.
public struct LinkRate: Equatable {
    /// Bits per second and frames per second, slow path first.
    public static let steps = [(1_000_000, 15), (2_500_000, 30), (5_000_000, 30), (10_000_000, 60), (16_000_000, 120)]
    /// The best step this session can use: the phone asks for 60 or 120 frames.
    private let top: Int
    public private(set) var step: Int
    private var goodSince: Double?
    private var lastDown = -Double.infinity
    private var lastUp = -Double.infinity
    /// Seconds of a good path before a step up. Longer after a step up that failed, so the picture does not go up and down all the time.
    private var upWait = 8.0

    public init(maxFrames: Int = 60) {
        top = Self.steps.lastIndex { $0.1 <= maxFrames } ?? 0
        step = top
    }
    public var bitRate: Int { Self.steps[step].0 }
    public var frameRate: Int { Self.steps[step].1 }

    /// Call one time each second. `lag`: how many milliseconds behind its best the phone shows frames, nil when the phone does not say.
    /// `backlog`: the most frames that waited to go out in that second. True when the step changed.
    public mutating func report(lag: Int?, backlog: Int, now: Double) -> Bool {
        // Seen on a good Wi-Fi at 60 frames: 3 frames wait for a moment. 5 is where the Mac starts to drop frames.
        if (lag ?? 0) > 250 || backlog >= 5 {
            goodSince = nil
            guard step > 0, now - lastDown >= 2 else { return false }
            if now - lastUp < 6 { upWait = min(upWait * 2, 64) }
            step -= 1
            lastDown = now
            return true
        }
        guard (lag ?? 0) < 100, backlog <= 3 else { goodSince = nil; return false }
        let since = goodSince ?? now
        goodSince = since
        guard step < top, now - since >= upWait else { return false }
        step += 1
        lastUp = now
        goodSince = now
        return true
    }
}
