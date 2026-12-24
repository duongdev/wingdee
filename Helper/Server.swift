import AppKit
import ApplicationServices
import IOKit.pwr_mgt
import Network
import WingdeeKit

/// Owns the listeners, the one connected phone, and everything a command can change.
final class Server: ObservableObject {
    @Published var phoneConnected = false
    @Published var key: Data
    @Published var casting = false
    @Published var accessibility = AXIsProcessTrusted()
    /// The Keychain refused the pairing key: the key changes on the next start and the phone must pair again.
    @Published var keyNotSaved = false
    @Published var modules: [VoiceModule] { didSet { save(); sendHello() } }
    @Published var castTarget: String { didSet { UserDefaults.standard.set(castTarget, forKey: "castTarget"); sendHello() } }

    /// Off until the owner turns it on: a paired phone can then see the screen.
    @Published var remoteDesktop = UserDefaults.standard.bool(forKey: "remoteDesktop") {
        didSet { UserDefaults.standard.set(remoteDesktop, forKey: "remoteDesktop"); startScreen() }
    }
    var screenAllowed: Bool { ScreenServer.allowed }
    private let screen = ScreenServer()

    private var tcp: NWListener?
    private var udp: NWListener?
    /// Every paired device that is connected now. All of them can control the Mac.
    private var clients: [ObjectIdentifier: CommandChannel] = [:]
    private var flows: [ObjectIdentifier: (channel: DatagramChannel, seen: Date)] = [:]
    private let maxClients = 4
    /// Connections whose handshake is not complete. They have not proved that they have the key.
    private var pending: [ObjectIdentifier: (channel: AnyObject, cancel: () -> Void)] = [:]
    private var castBusy = false
    private var talkEnded = Date()
    private let mic = PhoneMic()
    private var activeModule: String?

    let macName = Host.current().localizedName ?? "Mac"
    var blackHoleLoaded: Bool { AudioDevices.blackHole != nil }
    var pairingLink: PairingLink { PairingLink(name: macName, key: key) }

    init() {
        // After a failed write the Keychain can still hold a replaced key. Do not accept it again.
        let stale = UserDefaults.standard.bool(forKey: "keyNotSaved")
        if !stale, let saved = Keychain.load("helper-key"), saved.count == 32 {
            key = saved
        } else {
            let fresh = PairingLink.newKey()
            key = fresh
            let failed = !Keychain.save(fresh, account: "helper-key")
            keyNotSaved = failed
            UserDefaults.standard.set(failed, forKey: "keyNotSaved")
        }
        let stored = UserDefaults.standard.data(forKey: "modules").flatMap { try? JSONDecoder().decode([VoiceModule].self, from: $0) }
        modules = stored ?? VoiceModule.defaults
        castTarget = UserDefaults.standard.string(forKey: "castTarget") ?? ""
        mic.recoverInput()
        watchLock()
        start()
        Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            guard let self else { return }
            // The permission has no change notification.
            if AXIsProcessTrusted() != self.accessibility { self.refreshStatus() }
            // A phone pings each second. Silence means its Wi-Fi dropped: release what it held.
            for (id, flow) in self.flows where Date().timeIntervalSince(flow.seen) > 6 {
                Log.add("a phone sent no ping for 6 seconds")
                flow.channel.connection.cancel()
                self.flows[id] = nil
                self.releaseHeld()
            }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            self?.mic.stop()
            Input.restoreInputMethod()
            // Quit in a session: the cover, the virtual display and the sound tap go with the process. The lock and the brightness do not.
            if self?.screen.inSession == true, UserDefaults.standard.object(forKey: "lockAtEnd") as? Bool ?? true {
                MacLock.lock()
                // The cover goes away when this returns. Wait here until the lock screen is up, 3 seconds at most, so the desktop does not show.
                var waited = 0
                while !MacLock.locked, waited < 30 { usleep(100_000); waited += 1 }
                usleep(500_000)
            }
            Brightness.restore()
        }
    }

    #if DEBUG
    static func storedLink() -> PairingLink? {
        Keychain.load("helper-key").map { PairingLink(name: Host.current().localizedName ?? "Mac", key: $0) }
    }
    #endif

    private func save() {
        UserDefaults.standard.set(try? JSONEncoder().encode(modules), forKey: "modules")
    }

    /// A new key makes every paired phone unable to connect.
    func resetKey() {
        key = PairingLink.newKey()
        storeKey()
        start()
    }

    private func storeKey() {
        keyNotSaved = !Keychain.save(key, account: "helper-key")
        UserDefaults.standard.set(keyNotSaved, forKey: "keyNotSaved")
    }

    @Published var driverBusy = false
    @Published var driverError: String?

    func installVoiceDriver() {
        driverBusy = true
        driverError = nil
        VoiceDriver.install { [weak self] error in
            self?.driverError = error
            // The audio service needs a moment to start again and list the new device.
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                self?.driverBusy = false
                self?.refreshStatus()
                if error == nil, self?.blackHoleLoaded == false { self?.driverError = "The driver is installed but not loaded yet. Restart the Mac." }
            }
        }
    }

    func requestAccessibility() {
        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    func refreshStatus() {
        let trusted = AXIsProcessTrusted()
        if trusted != accessibility { Log.add("accessibility allowed: \(trusted)"); accessibility = trusted }
        sendHello()
        objectWillChange.send()
    }

    private func start() {
        dropPhone()
        pending.values.forEach { $0.cancel() }
        pending = [:]
        tcp?.cancel(); udp?.cancel()
        // The same port after each start: a phone that is away knows only the last port it saw.
        let number = UserDefaults.standard.integer(forKey: "tcpPort")
        // Port 0 means any port, so it must not count as a saved one.
        let saved = (1...65535).contains(number) ? NWEndpoint.Port(rawValue: UInt16(number)) : nil
        guard let udp = try? NWListener(using: Secure.parameters(key: key, udp: true)),
              let tcp = saved.flatMap({ try? NWListener(using: Secure.parameters(key: key, udp: false), on: $0) }) ?? (try? NWListener(using: Secure.parameters(key: key, udp: false))) else {
            Log.add("listeners did not start")
            return
        }
        tcp.stateUpdateHandler = { [weak self] in
            Log.add("tcp listener \($0), port \(tcp.port?.rawValue ?? 0)")
            if case .ready = $0, let port = tcp.port?.rawValue { UserDefaults.standard.set(Int(port), forKey: "tcpPort") }
            // The saved port is in use: take any port.
            if case .failed = $0, saved != nil { UserDefaults.standard.removeObject(forKey: "tcpPort"); self?.start() }
        }
        udp.stateUpdateHandler = { Log.add("udp listener \($0), port \(udp.port?.rawValue ?? 0)") }
        self.udp = udp; self.tcp = tcp
        udp.newConnectionHandler = { [weak self] connection in
            guard let self else { return }
            let channel = DatagramChannel(connection)
            channel.onDatagram = { [weak self, weak channel] in
                guard let self, let channel, self.flows[ObjectIdentifier(channel)] != nil else { return }
                self.flows[ObjectIdentifier(channel)]?.seen = Date()
                self.handle($0, from: channel)
            }
            channel.onReady = { [weak self, weak channel] in
                guard let self, let channel, self.pending.removeValue(forKey: ObjectIdentifier(channel)) != nil else { return }
                self.flows[ObjectIdentifier(channel)] = (channel, Date())
            }
            self.hold(channel) { channel.connection.cancel() }
            channel.start()
        }
        tcp.service = NWListener.Service(name: macName, type: wingdeeService)
        tcp.newConnectionHandler = { [weak self] connection in
            guard let self else { return }
            let channel = CommandChannel(connection)
            let from = "\(connection.endpoint)"
            Log.add("tcp connection from \(from)")
            channel.onReady = { [weak self, weak channel] in
                guard let self, let channel, self.pending.removeValue(forKey: ObjectIdentifier(channel)) != nil else { return }
                guard self.clients.count < self.maxClients else {
                    Log.add("refused \(from): \(self.maxClients) phones are connected")
                    channel.send(.busy)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { channel.close() }
                    return
                }
                self.clients[ObjectIdentifier(channel)] = channel
                Log.add("phone connected: \(from), \(self.clients.count) in all")
                self.phoneConnected = true
                self.sendHello()
            }
            channel.onCommand = { [weak self, weak channel] in
                if let self, let channel, self.clients[ObjectIdentifier(channel)] != nil { self.handle($0) }
            }
            channel.onClose = { [weak self, weak channel] in
                guard let self, let channel else { return }
                self.pending[ObjectIdentifier(channel)] = nil
                guard self.clients.removeValue(forKey: ObjectIdentifier(channel)) != nil else { return }
                Log.add("phone left: \(from), \(self.clients.count) in all")
                self.phoneConnected = !self.clients.isEmpty
                self.releaseHeld()
            }
            self.hold(channel) { channel.close() }
            channel.start()
        }
        udp.start(queue: .main)
        tcp.start(queue: .main)
        startScreen()
    }

    private func startScreen() {
        if remoteDesktop {
            // Shows the system prompt one time. After that the user must allow it in System Settings.
            if !ScreenServer.allowed { CGRequestScreenCaptureAccess() }
            // The prompt for audio capture must not come in a session, where the cover hides it.
            if !UserDefaults.standard.bool(forKey: "soundAsked"), UserDefaults.standard.object(forKey: "screenSound") as? Bool ?? true {
                UserDefaults.standard.set(true, forKey: "soundAsked")
                screen.askForSound()
            }
            screen.start(key: key) { [weak self] in self?.sendHello() }
        } else {
            screen.stop()
            sendHello()
        }
    }

    /// Keeps a connection until its handshake completes, for 5 seconds at most.
    private func hold(_ channel: AnyObject, cancel: @escaping () -> Void) {
        let id = ObjectIdentifier(channel)
        pending[id] = (channel, cancel)
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            if self?.pending.removeValue(forKey: id) != nil { Log.add("handshake timeout (wrong key, or not Wingdee)"); cancel() }
        }
    }

    /// Closes every phone. Used when the listeners start again, for example with a new key.
    private func dropPhone() {
        if !clients.isEmpty { Log.add("all phones dropped") }
        let old = clients.values
        clients = [:]
        old.forEach { $0.close() }
        flows.values.forEach { $0.channel.connection.cancel() }
        flows = [:]
        phoneConnected = false
        releaseHeld()
    }

    /// A lost phone must not leave a button held, the microphone open, or the input on BlackHole.
    // shortcut: the Mac does not know which phone held what, so one phone that leaves also ends a hold of another; track holds for each phone if two people use it at one time.
    private func releaseHeld() {
        Input.releaseAll()
        if let id = activeModule { voice(id: id, on: false) }
        if clients.isEmpty { mic.stop() }
    }

    /// One try for each lock: a wrong password must not lock the account by many tries.
    private var unlockTried = false
    private var unlockTyped = Date.distantPast

    private func unlock(_ password: String) {
        guard screen.inSession, MacLock.locked, !unlockTried, !password.isEmpty else { Log.add("unlock refused: no session, not locked, or tried before"); return }
        unlockTried = true
        Log.add("unlock: typing the password at the lock screen")
        // Wake the display, so the password field is there.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            // The session can end in this second. No session: no password.
            // Nothing was typed, so the try is not used.
            guard let self, self.screen.inSession, MacLock.locked else { self?.unlockTried = false; return }
            self.unlockTyped = Date()
            Input.type(password)
            Input.key(KeyStroke(code: 36, modifiers: []))
        }
    }

    private func watchLock() {
        let center = DistributedNotificationCenter.default()
        center.addObserver(forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in self?.sendHello() }
        center.addObserver(forName: Notification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.unlockTried = false
            // The password went in, then the session ended before the Mac opened: lock it again.
            if !self.screen.inSession, Date().timeIntervalSince(self.unlockTyped) < 10 { MacLock.lockAndCheck() }
            self.sendHello()
        }
        screen.onChange = { [weak self] in self?.sendHello() }
    }

    func sendHello() {
        guard let port = udp?.port?.rawValue else { return }
        let away = Tailscale.address(in: Tailscale.localAddresses()).flatMap { address in tcp?.port.map { "\(address):\($0.rawValue)" } }
        let hello = Command.hello(Hello(name: macName, udpPort: port, modules: modules.map(\.info), canCast: !castTarget.isEmpty, casting: casting, inputAllowed: accessibility, micReady: blackHoleLoaded, away: away, screenPort: remoteDesktop && screenAllowed ? screen.port : nil, locked: MacLock.locked))
        clients.values.forEach { $0.send(hello) }
    }

    private func handle(_ datagram: Datagram, from channel: DatagramChannel) {
        switch datagram {
        case let .move(dx, dy): Input.move(dx: dx, dy: dy)
        case let .scroll(dx, dy): Input.scroll(dx: dx, dy: dy)
        case let .ping(id): channel.send(.pong(id))
        case let .audio(pcm): mic.play(pcm)
        case .pong: break
        }
    }

    private func handle(_ command: Command) {
        switch command {
        case let .mouse(button, down): Input.mouse(button, down: down)
        case let .text(text): Input.type(text)
        case let .key(code, modifiers): Input.key(KeyStroke(code: code, modifiers: modifiers))
        case let .voice(id, on): voice(id: id, on: on)
        case let .voiceCancel(id):
            guard let module = modules.first(where: { $0.id == id }) else { return }
            Log.add("voice \(module.name): stop button, action \(module.cancel)")
            // Stop ends the conversation, so the Mac gets its own microphone back.
            if activeModule == nil || activeModule == id { activeModule = nil; mic.stop() }
            ModuleRunner.run(module.cancel)
        case let .cast(on):
            guard !castTarget.isEmpty, !castBusy else { return }
            castBusy = true
            Cast.set(on, target: castTarget) { [weak self] nowCasting in
                guard let self else { return }
                self.castBusy = false
                Log.add("cast wanted \(on), result \(nowCasting.map { "\($0)" } ?? "not found")")
                if let nowCasting { self.casting = nowCasting }
                self.sendHello()
            }
        case let .system(key): Input.system(key)
        case let .magnify(amount, phase): Input.magnify(amount, phase: phase)
        case let .drag(down): Input.mouse(.left, down: down, single: true)
        case let .scrollPhase(phase): Input.scrollPhase(phase)
        case .smartZoom: Input.gesture(22)
        // Clamped as whole numbers: a huge value must not reach the conversion back from a float.
        case let .screenSize(width, height): screen.resize(CGSize(width: max(0, min(width, 10_000)), height: max(0, min(height, 10_000))))
        case let .unlock(password): unlock(password)
        case let .screenSound(on): screen.setSound(on)
        case let .screenLag(ms): screen.setLag(ms)
        case let .screenFrames(frames): screen.setMaxFrames(frames)
        case .hello, .busy: break
        }
    }

    private func voice(id: String, on: Bool) {
        guard let module = modules.first(where: { $0.id == id }) else { return }
        if on {
            if let other = activeModule, other != id { voice(id: other, on: false) }
            activeModule = id
            // The input must be BlackHole before the module starts to listen.
            // Without BlackHole the module would listen to the wrong microphone, so it does not start.
            if !module.usesMic { mic.stop() }
            if module.usesMic, !mic.start() {
                Log.add("voice \(module.name): the phone microphone path did not start")
                activeModule = nil
                // Tell the phones, so the talk button does not show "listening" while the Mac hears nothing.
                clients.values.forEach { $0.send(.voice(id: id, on: false)) }
                return
            }
            Log.add("voice \(module.name): on")
            ModuleRunner.run(module.start)
        } else {
            guard activeModule == id else { return }
            activeModule = nil
            Log.add("voice \(module.name): off")
            ModuleRunner.run(module.stop)
            // A module with no stop action but a cancel action (Skydive) is a conversation that goes on after release.
            // If the Mac microphone came back now, the module would hear its own voice from the speakers and answer itself.
            // So the input stays on the phone (silent) until Stop, or for 2 minutes with no talk.
            let conversation = module.usesMic && ModuleAction(module.stop) == ModuleAction.none && module.info.canCancel
            talkEnded = Date()
            let ended = talkEnded
            // Else: give the module time to take the last words before the input changes back.
            DispatchQueue.main.asyncAfter(deadline: .now() + (conversation ? 120 : 0.6)) { [weak self] in
                if let self, self.activeModule == nil, self.talkEnded == ended { self.mic.stop() }
            }
        }
    }
}
