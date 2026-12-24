import Network
import SwiftUI
import WingdeeKit

/// The link to the Mac: discovery, both channels, reconnect, and the send helpers.
final class Remote: ObservableObject {
    @Published var link: PairingLink?
    @Published var hello: Hello?
    @Published var connected = false
    /// Changes each second. It has its own object, so only the latency text draws again and not the whole screen.
    let stats = LinkStats()
    /// Counts up each time the Mac says that it could not start a voice module.
    @Published var voiceRefused = 0
    /// The Mac refused this phone: another paired phone controls it.
    @Published var busy = false

    private var browser: NWBrowser?
    private var commands: CommandChannel?
    private var datagrams: DatagramChannel?
    private var pingTimer: Timer?
    private var pings: [UInt32: Date] = [:]
    private var nextPing: UInt32 = 0
    private var lastPong = Date()
    private var active = false
    private var remainder = CGPoint.zero
    private var scrollRemainder = CGPoint.zero

    init() {
        link = Keychain.load("phone-link").flatMap { String(data: $0, encoding: .utf8) }.flatMap(PairingLink.init)
    }

    func pair(_ link: PairingLink) {
        // The old Mac must lose this phone before the new key is used.
        teardown()
        // If the Keychain refuses, the pairing still works until the app stops.
        _ = Keychain.save(Data(link.url.absoluteString.utf8), account: "phone-link")
        self.link = link
        resume()
    }

    func forget() {
        _ = Keychain.save(nil, account: "phone-link")
        link = nil
        suspend()
    }

    /// Call when the app is on screen.
    func resume() {
        active = true
        guard let link, !connected, browser == nil else { return }
        let browser = NWBrowser(for: .bonjour(type: wingdeeService, domain: nil), using: .tcp)
        Log.add("search started")
        browser.stateUpdateHandler = { if case let .failed(error) = $0 { Log.add("search failed: \(error)") } else if case let .waiting(error) = $0 { Log.add("search waiting: \(error)") } }
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            Log.add("found \(results.count) Mac(s): \(results.map { "\($0.endpoint)" }.joined(separator: ", "))")
            guard let self, self.commands == nil else { return }
            let named = results.first { if case let .service(name, _, _, _) = $0.endpoint { name == link.name } else { false } }
            if let result = named ?? results.first { self.connect(to: result.endpoint, key: link.key) }
        }
        browser.start(queue: .main)
        self.browser = browser
    }

    /// Call when the app leaves the screen.
    func suspend() {
        active = false
        Log.add("app left the screen")
        teardown()
    }

    private func teardown() {
        browser?.cancel(); browser = nil
        stopGlide()
        pingTimer?.invalidate(); pingTimer = nil
        let old = commands
        commands = nil
        old?.close()
        datagrams?.connection.cancel(); datagrams = nil
        connected = false
        hello = nil
        stats.latencyMs = nil
        pings = [:]
    }

    private func connect(to endpoint: NWEndpoint, key: Data) {
        browser?.cancel(); browser = nil
        Log.add("connect to \(endpoint)")
        let channel = CommandChannel(NWConnection(to: endpoint, using: Secure.parameters(key: key, udp: false)))
        channel.onCommand = { [weak self, weak channel] command in
            guard let self, let channel else { return }
            if case .busy = command { Log.add("refused: another phone controls the Mac"); self.busy = true; return }
            if case .voice(_, false) = command { Log.add("the Mac could not start the voice module"); self.voiceRefused += 1; return }
            guard case let .hello(hello) = command else { return }
            if !self.connected { Log.add("connected, hello from \(hello.name), udp port \(hello.udpPort)") }
            self.busy = false
            self.hello = hello
            self.connected = true
            if self.datagrams == nil { self.openDatagrams(for: channel.connection, port: hello.udpPort, key: key) }
        }
        channel.onClose = { [weak self, weak channel] in
            guard let self, self.commands === channel else { return }
            Log.add("connection closed, retry")
            self.teardown()
            // A refused phone tries less often.
            DispatchQueue.main.asyncAfter(deadline: .now() + (self.busy ? 3 : 1)) { if self.active { self.resume() } }
        }
        commands = channel
        channel.start()
    }

    private func openDatagrams(for tcp: NWConnection, port: UInt16, key: Data) {
        guard case let .hostPort(host, _) = tcp.currentPath?.remoteEndpoint, let port = NWEndpoint.Port(rawValue: port) else { return }
        let channel = DatagramChannel(NWConnection(host: host, port: port, using: Secure.parameters(key: key, udp: true)))
        channel.onDatagram = { [weak self] datagram in
            guard let self, case let .pong(id) = datagram, let sent = self.pings.removeValue(forKey: id) else { return }
            self.lastPong = Date()
            let ms = Int((Date().timeIntervalSince(sent) * 1000).rounded())
            if self.stats.latencyMs != ms { self.stats.latencyMs = ms }
        }
        channel.start()
        datagrams = channel
        lastPong = Date()
        pingTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            // No answer for 4 seconds: the link is dead even if TCP has not noticed. Connect again.
            if Date().timeIntervalSince(self.lastPong) > 4 { Log.add("no pong for 4 seconds"); self.commands?.close(); return }
            self.nextPing &+= 1
            self.pings = self.pings.filter { Date().timeIntervalSince($0.value) < 5 }
            self.pings[self.nextPing] = Date()
            self.datagrams?.send(.ping(self.nextPing))
        }
    }

    // MARK: Send

    func send(_ command: Command) { commands?.send(command) }

    /// Keeps the fraction that does not fit in a whole pixel, so slow motion is not lost.
    func move(dx: Double, dy: Double) {
        remainder.x += dx; remainder.y += dy
        let x = remainder.x.rounded(.towardZero), y = remainder.y.rounded(.towardZero)
        guard x != 0 || y != 0 else { return }
        remainder.x -= x; remainder.y -= y
        datagrams?.send(.move(dx: Int16(clamping: Int(x)), dy: Int16(clamping: Int(y))))
    }

    func scroll(dx: Double, dy: Double) {
        scrollRemainder.x += dx; scrollRemainder.y += dy
        let x = scrollRemainder.x.rounded(.towardZero), y = scrollRemainder.y.rounded(.towardZero)
        guard x != 0 || y != 0 else { return }
        scrollRemainder.x -= x; scrollRemainder.y -= y
        datagrams?.send(.scroll(dx: Int16(clamping: Int(x)), dy: Int16(clamping: Int(y))))
    }

    private var glide: Timer?

    /// Continues a scroll after the finger lifts, and slows down like a Mac trackpad. Velocity is in scroll points per second.
    func glide(dx: Double, dy: Double) {
        stopGlide()
        guard UserDefaults.standard.object(forKey: "scrollMomentum") as? Bool ?? true, hypot(dx, dy) > 150 else { return }
        var velocity = CGPoint(x: dx, y: dy)
        let step = 1.0 / 60
        glide = Timer.scheduledTimer(withTimeInterval: step, repeats: true) { [weak self] timer in
            // 0.325 s is the time constant of a UIKit scroll view at its normal rate.
            let decay = exp(-step / 0.325)
            velocity.x *= decay; velocity.y *= decay
            self?.scroll(dx: velocity.x * step, dy: velocity.y * step)
            if self == nil || hypot(velocity.x, velocity.y) < 30 { timer.invalidate() }
        }
    }

    /// Call on each new touch: a touch stops the glide, as on a Mac trackpad.
    func stopGlide() { glide?.invalidate(); glide = nil }

    func click(_ button: MouseButton) {
        send(.mouse(button: button, down: true))
        send(.mouse(button: button, down: false))
    }

    func audio(_ pcm: Data) { datagrams?.send(.audio(pcm)) }
}

final class LinkStats: ObservableObject {
    @Published var latencyMs: Int?
}
