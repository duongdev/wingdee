import Foundation

/// One encoded picture of the Mac screen (HEVC). On the wire each frame follows its length as 4 bytes, big-endian.
public struct VideoFrame: Equatable {
    /// A key frame decodes with no frame before it, and has the parameter sets.
    public var key: Bool
    /// When the Mac captured it, in seconds since 1970. For the delay measurement.
    public var capturedAt: Double
    /// VPS, SPS and PPS. Empty when not a key frame.
    public var parameterSets: [Data]
    /// The NAL units, each after its length as 4 bytes.
    public var data: Data

    public static let maxLength = 16 << 20

    public init(key: Bool, capturedAt: Double, parameterSets: [Data], data: Data) {
        self.key = key; self.capturedAt = capturedAt; self.parameterSets = parameterSets; self.data = data
    }

    public func encoded() -> Data {
        var out = Data([key ? 1 : 0])
        withUnsafeBytes(of: capturedAt.bitPattern.bigEndian) { out.append(contentsOf: $0) }
        out.append(UInt8(clamping: parameterSets.count))
        for set in parameterSets.prefix(255) {
            withUnsafeBytes(of: UInt16(clamping: set.count).bigEndian) { out.append(contentsOf: $0) }
            out.append(set.prefix(Int(UInt16.max)))
        }
        out.append(data)
        return out
    }

    public init?(_ bytes: Data) {
        let bytes = Data(bytes)
        guard bytes.count >= 10 else { return nil }
        key = bytes[0] & 1 == 1
        capturedAt = Double(bitPattern: bytes[1..<9].reduce(UInt64(0)) { $0 << 8 | UInt64($1) })
        var at = 10
        parameterSets = []
        for _ in 0..<bytes[9] {
            guard at + 2 <= bytes.count else { return nil }
            let length = Int(bytes[at]) << 8 | Int(bytes[at + 1])
            at += 2
            guard at + length <= bytes.count else { return nil }
            parameterSets.append(Data(bytes[at..<at + length]))
            at += length
        }
        data = Data(bytes[at...])
    }
}

/// Cuts a byte stream into the frames that each follow a 4-byte length.
public struct VideoFrameReader {
    private var buffer = Data()
    /// The sound packets that came with the last push, in order.
    public private(set) var sound: [SoundPacket] = []
    public init() {}

    /// Nil when a length is over the limit: the stream is not usable any more.
    public mutating func push(_ data: Data) -> [VideoFrame]? {
        buffer.append(data)
        sound = []
        var frames: [VideoFrame] = []
        while buffer.count >= 4 {
            let length = buffer.prefix(4).reduce(0) { $0 << 8 | Int($1) }
            guard length <= VideoFrame.maxLength else { return nil }
            guard buffer.count >= 4 + length else { break }
            let body = buffer.subdata(in: buffer.startIndex + 4..<buffer.startIndex + 4 + length)
            if body.first == SoundPacket.mark {
                if let packet = SoundPacket(body) { sound.append(packet) }
            } else if let frame = VideoFrame(body) { frames.append(frame) }
            buffer = Data(buffer.dropFirst(4 + length))
        }
        return frames
    }

    public static func packet(_ frame: VideoFrame) -> Data {
        let body = frame.encoded()
        var out = Data()
        withUnsafeBytes(of: UInt32(body.count).bigEndian) { out.append(contentsOf: $0) }
        out.append(body)
        return out
    }
}

/// A piece of the sound of the Mac, on the same stream as the pictures. The Mac sends it only to a phone that asked with `screenSound`.
public struct SoundPacket: Equatable {
    /// The first byte of the body. A picture has 0 or 1 there.
    public static let mark: UInt8 = 2
    public var rate: UInt32
    /// Stereo Int16 in the byte order of the Mac and the iPhone (little-endian), left then right.
    // shortcut: not compressed, 1.5 Mbit/s at 48 kHz; use AAC or Opus when a slow link needs it.
    public var samples: Data

    public init?(_ body: Data) {
        let body = Data(body)
        guard body.count >= 5, body[0] == Self.mark else { return nil }
        rate = body[1..<5].reduce(0) { $0 << 8 | UInt32($1) }
        samples = Data(body[5...])
        guard rate >= 8000, rate <= 192_000, samples.count % 4 == 0 else { return nil }
    }

    /// With the 4-byte length in front, ready to send.
    public static func packet(rate: UInt32, samples: Data) -> Data {
        var out = Data()
        withUnsafeBytes(of: UInt32(samples.count + 5).bigEndian) { out.append(contentsOf: $0) }
        out.append(mark)
        withUnsafeBytes(of: rate.bigEndian) { out.append(contentsOf: $0) }
        out.append(samples)
        return out
    }
}
