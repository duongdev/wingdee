import Foundation
import Network
import Testing
@testable import WingdeeKit

@Test func datagramsRoundTrip() {
    let cases: [Datagram] = [
        .move(dx: -300, dy: 12), .scroll(dx: 0, dy: -32768), .ping(7), .pong(.max), .audio(Data([1, 2, 3])),
    ]
    for datagram in cases { #expect(Datagram(datagram.encoded()) == datagram) }
}

@Test func badDatagramsAreRejected() {
    #expect(Datagram(Data()) == nil)
    #expect(Datagram(Data([1, 0, 0])) == nil)
    #expect(Datagram(Data([99, 0, 0, 0, 0])) == nil)
}

@Test func framesSurviveSplitAndJoinedReads() throws {
    let a = Frame.encode(Data("hello".utf8)), b = Frame.encode(Data())
    let stream = a + b
    var reader = FrameReader()
    var frames: [Data] = []
    for byte in stream { frames += try reader.push(Data([byte])) }
    #expect(frames == [Data("hello".utf8), Data()])
    var joined = FrameReader()
    #expect(try joined.push(stream).count == 2)
}

@Test func oversizedFrameThrows() {
    var reader = FrameReader()
    #expect(throws: FrameError.self) { try reader.push(Data([0xFF, 0xFF, 0xFF, 0xFF])) }
}

@Test func commandsRoundTrip() throws {
    let hello = Hello(name: "Mac", udpPort: 5000, modules: [.init(id: "a", name: "Skydive", hold: true, usesMic: true, canCancel: true)], canCast: true, casting: false, inputAllowed: true, micReady: true)
    let cases: [Command] = [
        .hello(hello), .mouse(button: .right, down: true), .text("Đà Nẵng"),
        .key(code: 53, modifiers: [.command, .shift]), .voice(id: "a", on: true), .voiceCancel(id: "a"), .cast(on: true), .busy,
    ]
    for command in cases {
        #expect(try JSONDecoder().decode(Command.self, from: JSONEncoder().encode(command)) == command)
    }
}

@Test func pairingLinkRoundTrips() {
    let link = PairingLink(name: "Test's MacBook Pro", key: PairingLink.newKey())
    #expect(PairingLink(link.url.absoluteString) == link)
    #expect(link.fingerprint.count == 7)
    #expect(link.fingerprint != PairingLink(name: "x", key: PairingLink.newKey()).fingerprint)
    #expect(PairingLink("wingdee://pair?key=abcd") == nil)
    #expect(PairingLink("https://example.com") == nil)
    var hostile = URLComponents(string: link.url.absoluteString)!
    hostile.queryItems![0].value = "Mac\n\u{202E}Check code: 000 000 " + String(repeating: "x", count: 80)
    let cleaned = PairingLink(hostile.url!.absoluteString)!.name
    #expect(cleaned.count <= 40 && !cleaned.contains("\n") && !cleaned.contains(":") && !cleaned.unicodeScalars.contains("\u{202E}"))
}

@Test func moduleActionsParse() {
    #expect(ModuleAction("") == ModuleAction.none)
    #expect(ModuleAction("Ctrl+Space") == .keys([KeyStroke(code: 49, modifiers: .control)]))
    #expect(ModuleAction("esc esc") == .keys([KeyStroke(code: 53), KeyStroke(code: 53)]))
    #expect(ModuleAction("cmd+shift+d") == .keys([KeyStroke(code: 2, modifiers: [.command, .shift])]))
    #expect(ModuleAction("spokenly://start") == .url(URL(string: "spokenly://start")!))
    #expect(ModuleAction("ctrl+nope") == nil)
    #expect(ModuleAction("spokenly://start?mode_id=AbC") == .url(URL(string: "spokenly://start?mode_id=AbC")!))
}

@Test func typingDeltaCoversAppendDeleteAndReplace() {
    #expect(typingDelta(old: "", new: "a") == (0, "a"))
    #expect(typingDelta(old: "ab", new: "a") == (1, ""))
    #expect(typingDelta(old: "teh ", new: "the ") == (3, "he "))
    #expect(typingDelta(old: "same", new: "same") == (0, ""))
    // Telex: "a" then "s" becomes "á". One delete, one precomposed letter.
    #expect(typingDelta(old: "a", new: "a\u{0301}") == (1, "\u{00E1}"))
}

/// Proves TLS-PSK over TCP and DTLS-PSK over UDP work on this OS, and that a wrong key is refused.
@Test func channelsTalkOverLoopbackWithTheSameKeyOnly() async throws {
    let key = PairingLink.newKey()
    let tcp = try NWListener(using: Secure.parameters(key: key, udp: false))
    let udp = try NWListener(using: Secure.parameters(key: key, udp: true))
    var keep: [AnyObject] = []

    tcp.newConnectionHandler = { connection in
        let channel = CommandChannel(connection)
        channel.onCommand = { if case .text("ping") = $0 { channel.send(.text("pong")) } }
        channel.start(); keep.append(channel)
    }
    udp.newConnectionHandler = { connection in
        let channel = DatagramChannel(connection)
        channel.onDatagram = { if case let .ping(id) = $0 { channel.send(.pong(id)) } }
        channel.start(); keep.append(channel)
    }
    func port(_ listener: NWListener) async -> NWEndpoint.Port {
        await withCheckedContinuation { done in
            listener.stateUpdateHandler = { if case .ready = $0 { done.resume(returning: listener.port!) } }
            listener.start(queue: .main)
        }
    }
    let tcpPort = await port(tcp), udpPort = await port(udp)

    let reply: Command = await withCheckedContinuation { done in
        let channel = CommandChannel(NWConnection(host: "127.0.0.1", port: tcpPort, using: Secure.parameters(key: key, udp: false)))
        channel.onReady = { channel.send(.text("ping")) }
        channel.onCommand = { done.resume(returning: $0) }
        channel.start(); keep.append(channel)
    }
    #expect(reply == .text("pong"))
    #expect(negotiatedSuite(keep.last as! CommandChannel) == 0xCCAC, "forward-secret suite")

    let pong: Datagram = await withCheckedContinuation { done in
        let channel = DatagramChannel(NWConnection(host: "127.0.0.1", port: udpPort, using: Secure.parameters(key: key, udp: true)))
        channel.onDatagram = { done.resume(returning: $0) }
        channel.start(); channel.send(.ping(42)); keep.append(channel)
    }
    #expect(pong == .pong(42))
    let udpMeta = (keep.last as! DatagramChannel).connection.metadata(definition: NWProtocolTLS.definition) as? NWProtocolTLS.Metadata
    #expect(udpMeta.map { sec_protocol_metadata_get_negotiated_tls_ciphersuite($0.securityProtocolMetadata).rawValue } == 0xCCAC)

    let refused: Bool = await withCheckedContinuation { done in
        let channel = CommandChannel(NWConnection(host: "127.0.0.1", port: tcpPort, using: Secure.parameters(key: PairingLink.newKey(), udp: false)))
        var answered = false
        channel.onReady = { if !answered { answered = true; done.resume(returning: false) } }
        channel.onClose = { if !answered { answered = true; done.resume(returning: true) } }
        channel.start(); keep.append(channel)
    }
    #expect(refused)
    tcp.cancel(); udp.cancel()
}

private func negotiatedSuite(_ channel: CommandChannel) -> UInt16? {
    let meta = channel.connection.metadata(definition: NWProtocolTLS.definition) as? NWProtocolTLS.Metadata
    return meta.map { sec_protocol_metadata_get_negotiated_tls_ciphersuite($0.securityProtocolMetadata).rawValue }
}
