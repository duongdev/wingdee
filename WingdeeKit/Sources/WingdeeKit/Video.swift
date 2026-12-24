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
    public init() {}

    /// Nil when a length is over the limit: the stream is not usable any more.
    public mutating func push(_ data: Data) -> [VideoFrame]? {
        buffer.append(data)
        var frames: [VideoFrame] = []
        while buffer.count >= 4 {
            let length = buffer.prefix(4).reduce(0) { $0 << 8 | Int($1) }
            guard length <= VideoFrame.maxLength else { return nil }
            guard buffer.count >= 4 + length else { break }
            if let frame = VideoFrame(buffer.subdata(in: buffer.startIndex + 4..<buffer.startIndex + 4 + length)) { frames.append(frame) }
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
