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
        .key(code: 53, modifiers: [.command, .shift]), .voice(id: "a", on: true), .voiceCancel(id: "a"), .cast(on: true), .system(.playPause), .magnify(amount: -0.25, phase: 2), .drag(down: true), .scrollPhase(.glideBegan), .smartZoom, .screenSize(width: 1426, height: 952), .unlock(password: "test"), .screenSound(true), .screenLag(ms: 120), .screenFrames(120), .busy,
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

@Test func pointerFilterCutsTremorAndKeepsRealMoves() {
    let dt = 0.01
    // Tremor: 8 Hz, 0.1 rad/s. Compare how far the cursor swings with and without the filter.
    func swing(_ strength: Double) -> Double {
        var filter = PointerFilter(strength: strength), position = 0.0, low = 0.0, high = 0.0
        for step in 0..<300 {
            position += filter.filter(0.1 * sin(2 * .pi * 8 * Double(step) * dt), dt: dt) * dt
            low = min(low, position); high = max(high, position)
        }
        return high - low
    }
    #expect(swing(0.6) < swing(0) * 0.35)
    // A steady, fast turn keeps most of its speed.
    var filter = PointerFilter(strength: 0.6), last = 0.0
    for _ in 0..<100 { last = filter.filter(1.5, dt: dt) }
    #expect(last > 1.5 * 0.9)
}

@Test func dictationTypesOnlyFinishedPhrases() {
    // A recognizer that starts over after each pause.
    var buffer = DictationBuffer()
    #expect(buffer.hear("Every", phraseEnd: false) == "")
    #expect(buffer.hear("Every time I paws", phraseEnd: false) == "")
    #expect(buffer.hear("Every time I pause", phraseEnd: true) == "Every time I pause ")
    // The same end reported twice must not type twice.
    #expect(buffer.hear("Every time I pause", phraseEnd: true) == "")
    #expect(buffer.hear("And", phraseEnd: false) == "")
    #expect(buffer.pending == "And")
    #expect(buffer.hear("And speak again", phraseEnd: false) == "")
    // It starts over with no phrase end: the old phrase is typed, not lost.
    #expect(buffer.hear("It", phraseEnd: false) == "And speak again ")
    #expect(buffer.hear("It works", phraseEnd: false) == "")
    #expect(buffer.flush() == "It works ")
    #expect(buffer.flush() == "")

    // A correction of the first word is not a new start: the phrase is typed once.
    var fixed = DictationBuffer()
    #expect(fixed.hear("I scream for the team", phraseEnd: false) == "")
    #expect(fixed.hear("Ice cream for the team", phraseEnd: false) == "")
    #expect(fixed.flush() == "Ice cream for the team ")

    // A recognizer that repeats all the text in each result.
    var whole = DictationBuffer()
    #expect(whole.hear("Open the settings", phraseEnd: true) == "Open the settings ")
    #expect(whole.hear("Open the settings and close", phraseEnd: false) == "")
    #expect(whole.hear("Open the settings and close it", phraseEnd: true) == "and close it ")
}

@Test func pushGestureNeedsAPushAndAStop() {
    /// 100 samples a second: a push along x, a pause, then an acceleration against it.
    func run(push: Double, brake: Double, pause: Double = 0.1, profile: PushProfile = .standard) -> [PushEvent] {
        var detector = PushDetector(profile: profile, strictness: 0.65)
        var events: [PushEvent] = []
        var time = 0.0
        func feed(_ x: Double, for seconds: Double) {
            for _ in 0..<Int(seconds * 100) {
                if let event = detector.feed(x: x, y: 0.02, z: -0.01, time: time) { events.append(event) }
                time += 0.01
            }
        }
        feed(0, for: 0.2)
        feed(push * 0.6, for: 0.05); feed(push, for: 0.1)
        feed(0, for: pause)
        feed(-brake * 0.6, for: 0.03); feed(-brake, for: 0.05)
        feed(0, for: 0.5)
        return events
    }
    let sharp = run(push: 1.5, brake: 2)
    #expect(sharp.count == 1)
    #expect(abs((sharp.first?.push ?? 0) - 1.5) < 0.01 && abs((sharp.first?.brake ?? 0) - 2) < 0.01)
    // A slow move, a push with a soft stop, and a stop that comes too late are not the gesture.
    #expect(run(push: 0.3, brake: 0.4).isEmpty)
    #expect(run(push: 1.5, brake: 0.4).isEmpty)
    #expect(run(push: 1.5, brake: 2, pause: 0.9).isEmpty)

    let profile = PushProfile(samples: [
        PushEvent(push: 1.4, brake: 2.2, gap: 0.2), PushEvent(push: 0.2, brake: 0.3, gap: 0.25), PushEvent(push: 1.8, brake: 2.6, gap: 0.3),
    ])
    #expect(profile?.push == 1.4 && profile?.brake == 2.2)
    #expect(abs((profile?.gap ?? 0) - 0.45) < 0.001)
    #expect(PushProfile(text: profile?.text ?? "") == profile)
    #expect(PushProfile(samples: []) == nil && PushProfile(text: "1,2") == nil)

    // A learned way: the same push the other way is not the gesture.
    let away = PushProfile(samples: Array(repeating: sharp[0], count: 3))
    #expect((away?.direction[0] ?? 0) > 0.99)
    #expect(PushProfile(text: away?.text ?? "") == away)
    #expect(run(push: 1.5, brake: 2, profile: away ?? .standard).count == 1)
    #expect(run(push: -1.5, brake: -2, profile: away ?? .standard).isEmpty)
    #expect(run(push: -1.5, brake: -2).count == 1)
}

@Test func featuresFormOneValidList() {
    #expect(Set(Features.all.map(\.id)).count == Features.all.count)
    for feature in Features.all where feature.needs != nil { #expect(Features.feature(feature.needs) != nil) }

    let store = UserDefaults(suiteName: "features-test")!
    store.removePersistentDomain(forName: "features-test")
    #expect(Features.isOn(Features.voice, in: store))
    #expect(!Features.isOn(Features.raiseToTalk, in: store))
    store.set(true, forKey: Features.raiseToTalk.id)
    #expect(Features.isOn(Features.raiseToTalk, in: store))
    // A feature is off when the feature it needs is off, and its own switch keeps its value.
    store.set(false, forKey: Features.voice.id)
    #expect(!Features.isOn(Features.raiseToTalk, in: store))
    #expect(Features.isSet(Features.raiseToTalk, in: store))
}

@Test func tailscaleAddressIsSelected() {
    #expect(Tailscale.address(in: ["127.0.0.1", "192.168.1.20", "100.101.102.103"]) == "100.101.102.103")
    #expect(Tailscale.address(in: ["100.63.0.1", "100.128.0.1", "10.0.0.2"]) == nil)
    #expect(Tailscale.address(in: []) == nil)
}

@Test func videoFramesRoundTrip() {
    let key = VideoFrame(key: true, capturedAt: 1_798_000_000.25, parameterSets: [Data([1, 2]), Data(), Data([3])], data: Data([0, 0, 0, 1, 9]))
    let delta = VideoFrame(key: false, capturedAt: 2, parameterSets: [], data: Data())
    #expect(VideoFrame(key.encoded()) == key)
    #expect(VideoFrame(delta.encoded()) == delta)
    #expect(VideoFrame(Data([1, 2, 3])) == nil)
    // A parameter set that is longer than the rest of the frame.
    #expect(VideoFrame(Data([1] + [UInt8](repeating: 0, count: 8) + [1, 0, 9, 1])) == nil)

    var reader = VideoFrameReader()
    let stream = VideoFrameReader.packet(key) + VideoFrameReader.packet(delta)
    #expect(reader.push(stream.prefix(7)) == [])
    #expect(reader.push(stream.dropFirst(7)) == [key, delta])
    #expect(reader.push(Data([0xFF, 0xFF, 0xFF, 0xFF])) == nil)
}

@Test func soundPacketsShareTheStreamWithPictures() {
    let frame = VideoFrame(key: true, capturedAt: 1, parameterSets: [Data([1]), Data([2]), Data([3])], data: Data([9, 9]))
    let samples = Data([1, 0, 2, 0, 3, 0, 4, 0])
    var reader = VideoFrameReader()
    let frames = reader.push(SoundPacket.packet(rate: 48000, data: samples) + VideoFrameReader.packet(frame))
    #expect(frames == [frame])
    #expect(reader.sound.map(\.rate) == [48000])
    #expect(reader.sound.first?.data == samples)
    #expect(SoundPacket(Data([2, 0, 0, 187, 128])) == nil)
}

@Test func soundSurvivesTheCodec() throws {
    let encoder = try #require(SoundEncoder(rate: 48000)), decoder = try #require(SoundDecoder(rate: 48000))
    var frames = 0, peak: Float = 0, packets = 0, bytes = 0
    // One second of a 440 Hz tone, in the pieces the audio device gives.
    for chunk in 0..<94 {
        for packet in encoder.encode(frames: 512, fill: { left, right in
            for index in 0..<512 { left[index] = 0.5 * sin(Float(chunk * 512 + index) * 2 * .pi * 440 / 48000); right[index] = left[index] }
        }) {
            packets += 1; bytes += packet.count
            guard let sound = decoder.decode(packet), let left = sound.floatChannelData?[0] else { continue }
            frames += Int(sound.frameLength)
            for index in 0..<Int(sound.frameLength) { peak = max(peak, abs(left[index])) }
        }
    }
    #expect(packets > 40)
    #expect(bytes < 30_000)
    #expect(frames > 40_000 && frames <= 48_128)
    #expect(peak > 0.4 && peak < 0.7)
    #expect(decoder.decode(Data([1, 2, 3])) == nil)
}

@Test func linkRateGoesDownFastAndUpSlowly() {
    var rate = LinkRate()
    // The macro cannot hold a call that changes the value.
    func report(_ lag: Int?, _ backlog: Int, _ now: Double) -> Bool { rate.report(lag: lag, backlog: backlog, now: now) }
    #expect(rate.frameRate == 60)
    #expect(LinkRate(maxFrames: 120).frameRate == 120 && LinkRate(maxFrames: 120).bitRate == 16_000_000)
    #expect(report(400, 0, 0))
    // Not two steps in two seconds.
    #expect(!report(400, 0, 1))
    // A few frames that wait are normal on a good path.
    #expect(!report(nil, 3, 2))
    #expect(report(nil, 5, 2))
    #expect(rate.bitRate == 2_500_000)
    for second in 3..<10 { #expect(!report(20, 0, Double(second))) }
    #expect(report(20, 0, 11))
    // The step up failed: the next one waits longer.
    #expect(report(500, 0, 13))
    for second in 14..<29 { #expect(!report(20, 0, Double(second))) }
    #expect(report(20, 0, 30))
    // Never over the top step of the session.
    for second in 31..<100 { _ = report(20, 0, Double(second)) }
    #expect(rate.frameRate == 60)
    for second in 0..<20 { _ = report(900, 9, 100 + Double(second) * 2) }
    #expect(rate.bitRate == 1_000_000 && rate.frameRate == 15)
}
