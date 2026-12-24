import Foundation
import Network

public enum Secure {
    /// TLS 1.2 with a pre-shared key: the pairing key is the only credential.
    /// TCP for commands, DTLS over UDP for motion and audio.
    /// ECDHE gives forward secrecy: a key that leaks later cannot open recorded sessions.
    static let suite: UInt16 = 0xCCAC // TLS_ECDHE_PSK_WITH_CHACHA20_POLY1305_SHA256
    public static func parameters(key: Data, udp: Bool) -> NWParameters {
        let tls = NWProtocolTLS.Options()
        let sec = tls.securityProtocolOptions
        let keyData = key.withUnsafeBytes { DispatchData(bytes: $0) }
        let identity = Data("wingdee".utf8).withUnsafeBytes { DispatchData(bytes: $0) }
        sec_protocol_options_add_pre_shared_key(sec, keyData as __DispatchData, identity as __DispatchData)
        sec_protocol_options_append_tls_ciphersuite(sec, unsafeBitCast(suite, to: tls_ciphersuite_t.self))
        if udp {
            sec_protocol_options_set_min_tls_protocol_version(sec, .DTLSv12)
            sec_protocol_options_set_max_tls_protocol_version(sec, .DTLSv12)
            return NWParameters(dtls: tls, udp: NWProtocolUDP.Options())
        }
        sec_protocol_options_set_min_tls_protocol_version(sec, .TLSv12)
        sec_protocol_options_set_max_tls_protocol_version(sec, .TLSv12)
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        // A phone that left the Wi-Fi sends no close. Keepalive finds it in about 10 seconds.
        tcp.enableKeepalive = true
        tcp.keepaliveIdle = 5
        tcp.keepaliveInterval = 2
        tcp.keepaliveCount = 3
        return NWParameters(tls: tls, tcp: tcp)
    }
}

/// Reliable command stream over one NWConnection. All callbacks run on the main queue.
public final class CommandChannel {
    public let connection: NWConnection
    public var onCommand: ((Command) -> Void)?
    public var onReady: (() -> Void)?
    public var onClose: (() -> Void)?
    private var reader = FrameReader()
    private var closed = false

    public init(_ connection: NWConnection) { self.connection = connection }

    public func start() {
        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .ready: self?.onReady?()
            case let .failed(error): Log.add("tcp failed: \(error)"); self?.close()
            case let .waiting(error): Log.add("tcp waiting: \(error)"); self?.close()
            case .cancelled: self?.close()
            default: break
            }
        }
        connection.start(queue: .main)
        receive()
    }

    public func send(_ command: Command) {
        guard let json = try? JSONEncoder().encode(command) else { return }
        connection.send(content: Frame.encode(json), completion: .contentProcessed { _ in })
    }

    public func close() {
        guard !closed else { return }
        closed = true
        connection.cancel()
        onClose?()
    }

    private func receive() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if let data {
                guard let frames = try? self.reader.push(data) else { self.close(); return }
                for frame in frames {
                    if let command = try? JSONDecoder().decode(Command.self, from: frame) { self.onCommand?(command) }
                }
            }
            if let error { Log.add("tcp receive error: \(error)") } else if isComplete { Log.add("tcp closed by the other side") }
            if error != nil || isComplete { self.close() } else { self.receive() }
        }
    }
}

/// Unreliable datagrams over one NWConnection. All callbacks run on the main queue.
public final class DatagramChannel {
    public let connection: NWConnection
    public var onDatagram: ((Datagram) -> Void)?
    public var onReady: (() -> Void)?

    public init(_ connection: NWConnection) { self.connection = connection }

    public func start() {
        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .ready: Log.add("udp ready"); self?.onReady?()
            case let .failed(error): Log.add("udp failed: \(error)")
            case let .waiting(error): Log.add("udp waiting: \(error)")
            default: break
            }
        }
        connection.start(queue: .main)
        receive()
    }

    public func send(_ datagram: Datagram) {
        connection.send(content: datagram.encoded(), completion: .idempotent)
    }

    private func receive() {
        connection.receiveMessage { [weak self] data, _, _, error in
            guard let self else { return }
            if let data, let datagram = Datagram(data) { self.onDatagram?(datagram) }
            if error == nil { self.receive() }
        }
    }
}
