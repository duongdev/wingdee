import Foundation

public let wingdeeService = "_wingdee._tcp"

/// Unreliable messages. Loss is acceptable, order is not guaranteed.
public enum Datagram: Equatable {
    case move(dx: Int16, dy: Int16)
    case scroll(dx: Int16, dy: Int16)
    case ping(UInt32)
    case pong(UInt32)
    /// 16 kHz mono Int16 little-endian PCM.
    case audio(Data)

    public func encoded() -> Data {
        var out = Data()
        func put<T: FixedWidthInteger>(_ v: T) { withUnsafeBytes(of: v.bigEndian) { out.append(contentsOf: $0) } }
        switch self {
        case let .move(dx, dy): out.append(1); put(dx); put(dy)
        case let .scroll(dx, dy): out.append(2); put(dx); put(dy)
        case let .ping(id): out.append(3); put(id)
        case let .pong(id): out.append(4); put(id)
        case let .audio(pcm): out.append(5); out.append(pcm)
        }
        return out
    }

    public init?(_ data: Data) {
        guard let type = data.first else { return nil }
        let body = data.dropFirst()
        func int<T: FixedWidthInteger>(_ offset: Int) -> T? {
            let size = MemoryLayout<T>.size
            guard body.count >= offset + size else { return nil }
            return body.dropFirst(offset).prefix(size).reduce(T.zero) { ($0 << 8) | T(truncatingIfNeeded: $1) }
        }
        switch type {
        case 1: guard body.count == 4, let dx: Int16 = int(0), let dy: Int16 = int(2) else { return nil }; self = .move(dx: dx, dy: dy)
        case 2: guard body.count == 4, let dx: Int16 = int(0), let dy: Int16 = int(2) else { return nil }; self = .scroll(dx: dx, dy: dy)
        case 3: guard body.count == 4, let id: UInt32 = int(0) else { return nil }; self = .ping(id)
        case 4: guard body.count == 4, let id: UInt32 = int(0) else { return nil }; self = .pong(id)
        case 5: self = .audio(Data(body))
        default: return nil
        }
    }
}

public enum MouseButton: String, Codable { case left, right }

public struct Modifiers: OptionSet, Codable, Hashable {
    public let rawValue: UInt8
    public init(rawValue: UInt8) { self.rawValue = rawValue }
    public static let command = Modifiers(rawValue: 1)
    public static let shift = Modifiers(rawValue: 2)
    public static let option = Modifiers(rawValue: 4)
    public static let control = Modifiers(rawValue: 8)
}

public struct VoiceModuleInfo: Codable, Equatable, Identifiable {
    public var id: String
    public var name: String
    public var hold: Bool
    public var usesMic: Bool
    public var canCancel: Bool
    public init(id: String, name: String, hold: Bool, usesMic: Bool, canCancel: Bool) {
        self.id = id; self.name = name; self.hold = hold; self.usesMic = usesMic; self.canCancel = canCancel
    }
}

public struct Hello: Codable, Equatable {
    public var name: String
    public var udpPort: UInt16
    public var modules: [VoiceModuleInfo]
    public var canCast: Bool
    public var casting: Bool
    /// False until the helper has the Accessibility permission. Without it the Mac drops all input.
    public var inputAllowed: Bool
    /// False when the virtual microphone (BlackHole) is not loaded on the Mac.
    public var micReady: Bool
    /// Where the phone finds this Mac when it is not on the same network: "address:port" on Tailscale. Nil when the Mac has no Tailscale.
    public var away: String?
    /// The port that sends the picture of the Mac screen. Nil when remote desktop is off on the Mac.
    public var screenPort: UInt16?
    /// The Mac shows its lock screen. Nil: an older helper.
    public var locked: Bool?
    public init(name: String, udpPort: UInt16, modules: [VoiceModuleInfo], canCast: Bool, casting: Bool, inputAllowed: Bool, micReady: Bool, away: String? = nil, screenPort: UInt16? = nil, locked: Bool? = nil) {
        self.name = name; self.udpPort = udpPort; self.modules = modules; self.canCast = canCast; self.casting = casting
        self.inputAllowed = inputAllowed; self.micReady = micReady; self.away = away; self.screenPort = screenPort; self.locked = locked
    }
}

public enum ScrollPhase: String, Codable, Sendable { case began, ended, glideBegan, glideEnded }

public enum Tailscale {
    /// The first address in 100.64.0.0/10, the range Tailscale gives its devices.
    public static func address(in addresses: [String]) -> String? {
        addresses.first {
            let parts = $0.split(separator: ".", omittingEmptySubsequences: false).compactMap { UInt8($0) }
            return parts.count == 4 && parts[0] == 100 && (64...127).contains(parts[1])
        }
    }

    /// The IPv4 addresses of this device.
    public static func localAddresses() -> [String] {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return [] }
        defer { freeifaddrs(list) }
        var out: [String] = []
        var next = list
        while let entry = next {
            next = entry.pointee.ifa_next
            guard let address = entry.pointee.ifa_addr, address.pointee.sa_family == sa_family_t(AF_INET) else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(address, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 { out.append(String(cString: host)) }
        }
        return out
    }
}

/// A key that is not on the key code table: the Mac takes it as a media key or runs a system action.
public enum SystemKey: String, Codable, CaseIterable, Sendable {
    case playPause, next, previous, volumeUp, volumeDown, mute, brightnessUp, brightnessDown, sleepDisplay, notifications
}

public enum Command: Codable, Equatable {
    // Mac to phone
    case hello(Hello)
    // Phone to Mac
    case mouse(button: MouseButton, down: Bool)
    case text(String)
    case key(code: UInt16, modifiers: Modifiers)
    /// Mac to phone with `on` false: the Mac could not start this module.
    case voice(id: String, on: Bool)
    case voiceCancel(id: String)
    case cast(on: Bool)
    // shortcut: a helper older than this command drops it with no message; add a version to Hello when helpers ship outside source builds.
    case system(SystemKey)
    /// A trackpad pinch. `phase`: 1 began, 2 changed, 4 ended. `amount` is the change of the zoom since the last message (0.1 is 10 % larger).
    case magnify(amount: Double, phase: Int)
    /// The left button for a drag that starts with a tap and then a touch that moves. Always one click, never the second click of a double-click.
    case drag(down: Bool)
    /// Marks the scroll messages that follow as a two-finger scroll or its glide, so apps treat them like a trackpad (page swipes, bounce at the end).
    case scrollPhase(ScrollPhase)
    /// The size in points of the Mac desktop the phone wants for the screen view. The Mac makes a display of this size for the session. 0: the Mac display as it is.
    case screenSize(width: Int, height: Int)
    /// The login password of the Mac, to type at its lock screen. Only in a Mac screen session, one try for each lock. Never log this command.
    case unlock(password: String)
    /// The phone wants the sound of the Mac in the Mac screen session, or not. The Mac speakers are silent while it is on. Off at the start of each session.
    case screenSound(Bool)
    /// Phone to Mac, one time each second in a Mac screen session: how many milliseconds behind its best the phone shows the frames. The Mac lowers the quality when this is high.
    case screenLag(ms: Int)
    /// The most frames each second the phone wants for the Mac screen: 60 or 120. 60 when the phone does not say.
    case screenFrames(Int)
    /// A double tap with two fingers.
    case smartZoom
    /// Mac to phone, before it closes the connection: another phone controls this Mac.
    case busy
}

public enum Frame {
    public static let maxLength = 1 << 20

    public static func encode(_ payload: Data) -> Data {
        var out = Data()
        withUnsafeBytes(of: UInt32(payload.count).bigEndian) { out.append(contentsOf: $0) }
        out.append(payload)
        return out
    }
}

public struct FrameError: Error {}

/// Splits a byte stream into length-prefixed frames.
public struct FrameReader {
    private var buffer = Data()
    public init() {}

    public mutating func push(_ data: Data) throws -> [Data] {
        buffer.append(data)
        var frames: [Data] = []
        while buffer.count >= 4 {
            let length = buffer.prefix(4).reduce(0) { ($0 << 8) | Int($1) }
            guard length <= Frame.maxLength else { throw FrameError() }
            guard buffer.count >= 4 + length else { break }
            frames.append(Data(buffer.dropFirst(4).prefix(length)))
            buffer = Data(buffer.dropFirst(4 + length))
        }
        return frames
    }
}
