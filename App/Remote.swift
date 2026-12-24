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
    /// The connection goes over Tailscale and not the local network.
    @Published var away = false
    private let path = NWPathMonitor()

    private var browser: NWBrowser?
    private var commands: CommandChannel?
    /// The address of the connected Mac, for the other connections to it.
    var host: NWEndpoint.Host? {
        if case let .hostPort(host, _) = commands?.connection.currentPath?.remoteEndpoint { host } else { nil }
    }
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
        // Wi-Fi to mobile data, or Tailscale on: search again at once. A live connection that died is found by the ping.
        path.pathUpdateHandler = { [weak self] _ in
            guard let self, self.active, !self.connected else { return }
            Log.add("network changed, search again")
            self.teardown()
            self.resume()
        }
        path.start(queue: .main)
    }

    func pair(_ link: PairingLink) {
        // The old Mac must lose this phone before the new key is used.
        teardown()
        // The saved Mac password is for the Mac of the old key only.
        if link.key != self.link?.key { MacPassword.remove() }
        // If the Keychain refuses, the pairing still works until the app stops.
        _ = Keychain.save(Data(link.url.absoluteString.utf8), account: "phone-link")
        UserDefaults.standard.removeObject(forKey: "awayAddress")
        self.link = link
        resume()
    }

    func forget() {
        MacPassword.remove()
        _ = Keychain.save(nil, account: "phone-link")
        UserDefaults.standard.removeObject(forKey: "awayAddress")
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
        // shortcut: a slow Bonjour answer at home makes the phone use Tailscale until the next connect; race both paths if that hurts.
        // Bonjour does not work over Tailscale. With no Mac found here after a moment, try the address the Mac gave last time.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            guard let self, self.browser === browser, self.commands == nil, let saved = UserDefaults.standard.string(forKey: "awayAddress"),
                  let split = saved.lastIndex(of: ":"), let port = NWEndpoint.Port(String(saved[saved.index(after: split)...])) else { return }
            self.connect(to: .hostPort(host: NWEndpoint.Host(String(saved[..<split])), port: port), key: link.key, away: true)
            // With Tailscale off the address gives no answer. Stop soon, so the search here can run again.
            let attempt = self.commands
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
                if let self, let attempt, self.commands === attempt, !self.connected { attempt.close() }
            }
        }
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

    private func connect(to endpoint: NWEndpoint, key: Data, away: Bool = false) {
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
            self.away = away
            if let address = hello.away { UserDefaults.standard.set(address, forKey: "awayAddress") }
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
        // Common modes: the timer must also run while a finger moves a scroll view (the zoomed Mac screen, Settings). If not, the pings stop and the link is taken for dead.
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            // No answer for 4 seconds: the link is dead even if TCP has not noticed. Connect again.
            if Date().timeIntervalSince(self.lastPong) > 4 { Log.add("no pong for 4 seconds"); self.commands?.close(); return }
            self.nextPing &+= 1
            self.pings = self.pings.filter { Date().timeIntervalSince($0.value) < 5 }
            self.pings[self.nextPing] = Date()
            self.datagrams?.send(.ping(self.nextPing))
        }
        RunLoop.main.add(timer, forMode: .common)
        pingTimer = timer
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
    func glide(dx: Double, dy: Double, phased: Bool = false) {
        stopGlide()
        guard UserDefaults.standard.object(forKey: "scrollMomentum") as? Bool ?? true, hypot(dx, dy) > 150 else { return }
        var velocity = CGPoint(x: dx, y: dy)
        let step = 1.0 / 60
        glidePhased = phased
        if phased { send(.scrollPhase(.glideBegan)) }
        glide = Timer.scheduledTimer(withTimeInterval: step, repeats: true) { [weak self] timer in
            // 0.325 s is the time constant of a UIKit scroll view at its normal rate.
            let decay = exp(-step / 0.325)
            velocity.x *= decay; velocity.y *= decay
            self?.scroll(dx: velocity.x * step, dy: velocity.y * step)
            if self == nil || hypot(velocity.x, velocity.y) < 30 { self?.stopGlide() ?? timer.invalidate() }
        }
    }

    /// Call on each new touch: a touch stops the glide, as on a Mac trackpad.
    func stopGlide() {
        if glide != nil, glidePhased { send(.scrollPhase(.glideEnded)) }
        glide?.invalidate(); glide = nil
    }

    private var glidePhased = false

    func click(_ button: MouseButton) {
        send(.mouse(button: button, down: true))
        send(.mouse(button: button, down: false))
    }

    func audio(_ pcm: Data) { datagrams?.send(.audio(pcm)) }
}

final class LinkStats: ObservableObject {
    @Published var latencyMs: Int?
}
