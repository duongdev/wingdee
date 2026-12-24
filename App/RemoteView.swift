import SwiftUI
import WingdeeKit

/// The one screen: trackpad, the two hold buttons, keyboard, voice module, cast.
struct RemoteView: View {
    @EnvironmentObject var remote: Remote
    // Not observed here: the dot moves 100 times a second, and only the ring must draw again.
    @State private var pointer = Pointer()
    @State private var mic = Mic()
    @State private var dictation = Dictation()
    @State private var pointing = false
    /// The pointer stays on with no thumb on the button.
    @State private var pointLocked = false
    /// The press that took the lock off: its release must not act.
    @State private var skipPointRelease = false
    @State private var pointStart = Date()
    @State private var talkingModule: VoiceModuleInfo?
    @State private var notice: String?
    /// The dictated phrase that is not finished, so not on the Mac yet.
    @State private var heard = ""
    @State private var showKeys = false
    @State private var showSettings = false
    @State private var talkStart = Date()
    @State private var talkLocked = false
    @State private var skipRelease = false
    @AppStorage("reach") private var reach = 0.74
    @AppStorage("voiceModule") private var moduleID = ""
    @AppStorage("keepAwake") private var keepAwake = true
    @AppStorage("raiseToTalk") private var raiseToTalk = false
    @AppStorage("keysLow") private var keysLow = false
    @AppStorage("pushToSend") private var pushToSend = false
    @AppStorage("voice") private var voiceOn = true
    @AppStorage("airPointer") private var pointOn = true
    @State private var sendGesture = SendGesture()
    /// The send gesture was found. Enter goes to the Mac when the countdown ends.
    @State private var sending: Task<Void, Never>?
    @State private var keyboardUp = false
    /// The proximity sensor started the talk that runs now.
    @State private var raised = false
    @StateObject private var layout = PadLayout()
    @State private var editing = false
    /// Edit mode shows the Mac screen view, with a placeholder for the picture.
    @State private var editScreen = false
    /// The side column of the Mac screen view has room for the scroll strip.
    @State private var columnStrip = true
    /// The trackpad covers the whole screen.
    @State private var padFull = false
    @Namespace private var padSpace
    @AppStorage("screen") private var screenOn = false
    @StateObject private var screen = ScreenStream()
    /// The Mac screen covers the remote, with a trackpad and a few actions.
    @State private var screenSession = false
    @State private var sessionKeys = false
    /// 1 point of the phone is this many points of the Mac desktop. 1.5 is one Mac pixel for one phone pixel. 0: no virtual display.
    @AppStorage("screenScale") private var screenScale = 1.5
    /// The room the picture has now.
    @State private var screenSlot = CGSize.zero
    /// The Mac has the size of the picture. The stream starts after that, so the picture does not change shape at the start.
    @State private var sizeSent = false
    /// One unlock try for each session.
    @State private var unlockTried = false
    @AppStorage("screenSound") private var screenSound = true
    @AppStorage("screenFast") private var screenFast = false
    /// The Duo is half open, like a laptop.
    @State private var halfOpen = false
    /// The reach value when a drag on the resize handle started.
    @State private var reachStart: Double?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase

    /// Empty with the voice feature off: then there is no talk button, no module menu and no raise to talk.
    private var modules: [VoiceModuleInfo] { voiceOn ? (remote.hello?.modules ?? []) + [Dictation.module] : [] }
    private var module: VoiceModuleInfo? { modules.first { $0.id == moduleID } ?? modules.first }
    private var talking: Bool { talkingModule != nil }
    /// The user moved the talk button to another place. Then the bottom row has only the point button.
    private var talkMoved: Bool { layout.contains(PadButton.talk.id) }

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.width < 600
            // Unfolded and turned upright: too narrow for two halves, so the keys go above the controls.
            let wide = !compact && geo.size.width > geo.size.height
            // Duo closed: the status bar is a column on the right. The scroll strip goes below it, under the right thumb.
            let side = geo.safeAreaInsets.trailing
            let stripInColumn = side >= 60
            HStack(spacing: 12) {
                if wide {
                    // Duo open: the right side stays the same as closed. The left side has the keys.
                    KeyboardPanel(remote: remote, layout: layout, editing: editing, autofocus: false)
                        // Low is in reach of the left thumb. The iPhone keyboard covers the lower part, so the keys go up while it shows.
                        .frame(maxHeight: .infinity, alignment: keysLow && !keyboardUp ? .bottom : .top)
                        .animation(.snappy(duration: 0.25), value: keyboardUp)
                }
                VStack(spacing: 12) {
                    if editing { editBar(compact: compact) } else { header }
                    if showKeys && compact {
                        // The talk button is hidden here. A locked microphone must stay visible and stoppable.
                        if talking {
                            HStack {
                                Waveform(animated: !reduceMotion).accessibilityHidden(true)
                                Text("\(talkingModule?.name ?? "") hears your phone").font(.footnote.weight(.medium)).foregroundStyle(Theme.talk)
                                Spacer()
                                Button("Stop listening") { endTalk(); Haptic.firm() }
                                    .font(.subheadline.weight(.bold)).foregroundStyle(Theme.talk).frame(minHeight: 44)
                            }
                        }
                        // The system keyboard covers the lower half, so the keys go to the top.
                        KeyboardPanel(remote: remote, layout: layout, editing: editing, autofocus: true) { showKeys = false }
                            .frame(maxHeight: .infinity, alignment: .top)
                    } else {
                        if !compact && !wide { KeyboardPanel(remote: remote, layout: layout, editing: editing, autofocus: false) }
                        // Everything the thumb must reach is in the lower part. The top is only for reading.
                        VStack(spacing: 8) {
                            Spacer(minLength: 0)
                            if editing || !shown(layout[.quick], keyboard: compact).isEmpty { padRow(.quick, height: 44, keyboard: compact) }
                        }
                        VStack(spacing: 12) {
                            HStack(spacing: 8) {
                                // In full screen the trackpad is in an overlay. Its place here stays, so the layout does not jump.
                                Group { if padFull { Color.clear } else { trackpad.matchedGeometryEffect(id: "pad", in: padSpace) } }
                                    .disabled(editing).opacity(editing ? 0.35 : 1)
                                    .overlay(alignment: .top) { if editing { resizeHandle(base: geo.size.height - 80) } }
                                if !stripInColumn { stripColumn.frame(width: 52) }
                            }
                            if editing || !shown(layout[.below], keyboard: compact).isEmpty { padRow(.below, height: 52, keyboard: compact) }
                            if pointOn || (module != nil && !talkMoved) { holdRow.disabled(editing).opacity(editing ? 0.35 : 1) }
                        }
                        // Upright and unfolded, the keys take the top, so the controls get less.
                        .frame(height: max(300, (geo.size.height - 80) * reach * (!compact && !wide ? 0.72 : 1)))
                    }
                }
                if stripInColumn {
                    stripColumn
                        .frame(width: side - 14)
                        .padding(.top, max(170 - geo.safeAreaInsets.top, (geo.size.height - 80) * (1 - reach) + 60))
                }
            }
            // Before the safe area change: after it, the strip column got no touches in edit mode.
            .modifier(PadReorder(editing: editing, layout: layout))
            .padding(.leading, 16).padding(.trailing, stripInColumn ? 8 : 16).padding(.bottom, 12).padding(.top, 8)
            .ignoresSafeArea(.container, edges: stripInColumn ? .trailing : [])
        }
        // The software keyboard covers the lower buttons. It must not push the layout together.
        .ignoresSafeArea(.keyboard)
        .foregroundStyle(Theme.text)
        .background(Theme.ground.ignoresSafeArea())
        // After a cancel the gesture is watched again: the person can still send when ready.
        .overlay {
            if padFull {
                ZStack {
                    Theme.ground.ignoresSafeArea().transition(.opacity)
                    trackpad.matchedGeometryEffect(id: "pad", in: padSpace).padding(8)
                }
            }
        }
        .overlay { if screenSession || (editing && editScreen) { sessionView.transition(.opacity) } }
        // A toast: a message must not move the controls. After the Mac screen view, so it shows on top of it.
        .overlay(alignment: .top) {
            if let status { statusLine.padding(.top, 64).padding(.horizontal, 24).transition(.opacity).allowsHitTesting(false) }
        }
        .animation(.snappy(duration: 0.25), value: status)
        .onChange(of: editing) { if !editing { editScreen = false } }
        // The Mac lowers the quality of the picture when the phone is late.
        .onChange(of: screen.lag) { _, lag in if screenSession, lag > 0 { remote.send(.screenLag(ms: lag)) } }
        // The Mac sends its sound only to a phone that asks, after the picture came.
        .task(id: "\(screenSession) \(screen.aspect != nil) \(screenSound)") {
            screen.sound.muted = !screenSound
            if screenSession, screen.aspect != nil { remote.send(.screenSound(screenSound)) }
        }
        // The Mac is at its lock screen in a session: Face ID, then the Mac types the password. One try.
        .task(id: "\(screenSession) \(remote.hello?.locked == true) \(screen.aspect != nil)") {
            guard screenSession else { unlockTried = false; return }
            guard remote.hello?.locked == true, screen.aspect != nil, !unlockTried, MacPassword.saved else { return }
            unlockTried = true
            guard let password = await MacPassword.read(mac: remote.link?.name ?? "your Mac") else { show("No Face ID: type the Mac password with the keyboard"); return }
            guard screenSession, remote.hello?.locked == true else { return }
            remote.send(.unlock(password: password))
            try? await Task.sleep(for: .seconds(6))
            if screenSession, remote.hello?.locked == true { show("The Mac did not unlock. Type the password with the keyboard.") }
        }
        // No endless wait for a picture that will not come.
        .onChange(of: screen.closed) {
            guard screen.closed, screenSession else { return }
            screenSession = false; sessionKeys = false
            show("The Mac ended the screen session")
        }
        .onChange(of: "\(screenSession) \(screenOn) \(remote.hello?.screenPort ?? 0) \(remote.connected)", initial: true) { watchScreen() }
        // Above the full screen trackpad: the countdown must always show.
        .overlay { if sending != nil { SendCountdown { cancelSend(); Haptic.warning(); watchForSend() } } }
        .sheet(isPresented: $showSettings) {
            SettingsSheet { endTalk(); stopPointing(click: false); showKeys = false; padFull = false; editing = true }.environmentObject(layout)
        }
        .onChange(of: remote.connected) { _, connected in
            if connected { Haptic.success() } else { Haptic.warning(); sendGesture.stop(); cancelSend(); stopPointing(click: false); talkingModule = nil; talkLocked = false; skipRelease = false; mic.stop(); dictation.stop() }
        }
        // The system can take a touch away with no "ended" event. Do not leave the pointer or the microphone on.
        .onChange(of: remote.voiceRefused) { _, _ in
            endTalk()
            show("The Mac could not start the microphone. Try again.")
        }
        .onChange(of: phase) { _, phase in
            if phase != .active { stopPointing(click: false); endTalk(); skipRelease = false; sendGesture.stop(); cancelSend() }
        }
        .onChange(of: keepAwake, initial: true) { _, on in UIApplication.shared.isIdleTimerDisabled = on }
        // Only while the remote is in use: the sensor turns the screen off when something is near it.
        .onChange(of: voiceOn) { _, on in if !on { endTalk(); sendGesture.stop(); cancelSend() } }
        .onChange(of: pointOn) { _, on in if !on { stopPointing(click: false) } }
        .onChange(of: raiseToTalk && voiceOn && phase == .active && !editing, initial: true) { _, on in UIDevice.current.isProximityMonitoringEnabled = on }
        .onReceive(NotificationCenter.default.publisher(for: UIDevice.proximityStateDidChangeNotification)) { _ in
            if UIDevice.current.proximityState { raise() } else if raised { raised = false; endTalk(); Haptic.talkOff() }
        }
        .onChange(of: talking) { _, talking in if !talking { raised = false } }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in keyboardUp = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in keyboardUp = false }
        .onDisappear {
            pointer.stop(); mic.stop(); dictation.stop()
            UIApplication.shared.isIdleTimerDisabled = false
            UIDevice.current.isProximityMonitoringEnabled = false
        }
    }

    // MARK: Parts

    /// The picture runs while the feature is on and the Mac offers it.
    private func watchScreen() {
        guard screenSession, screenOn, remote.connected, sizeSent, let port = remote.hello?.screenPort, let host = remote.host, let key = remote.link?.key else {
            screen.stop()
            // The Mac went away or turned the picture off: back to the remote.
            if screenSession, !(screenOn && remote.connected && remote.hello?.screenPort != nil) { screenSession = false; sessionKeys = false }
            if !screenSession { sizeSent = false }
            return
        }
        if !screen.running { screen.start(host: host, port: port, key: key) }
    }

    private var sessionView: some View {
        GeometryReader { geo in
            let landscape = geo.size.width > geo.size.height
            // Duo: the system keeps a column at one side for the status items and the camera. The buttons go there, so the picture loses nothing.
            let lead = geo.safeAreaInsets.leading >= 60, trail = geo.safeAreaInsets.trailing >= 60
            let inColumn = lead || trail
            let edit = editing && editScreen
            let picture = ZStack {
                if edit {
                    sessionPlaceholder
                } else if screen.aspect == nil {
                    VStack(spacing: 10) { ProgressView(); Text("Waiting for the Mac screen").font(.footnote).foregroundStyle(Theme.muted) }
                }
                if !edit {
                    ScreenView(stream: screen).aspectRatio(screen.aspect ?? 16 / 10, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(alignment: .topLeading) {
                            if screen.lag >= 300 {
                                Label("Slow connection, \(screen.lag) ms late", systemImage: "wifi.exclamationmark")
                                    .font(.caption.weight(.semibold)).foregroundStyle(Theme.text)
                                    .padding(.horizontal, 10).padding(.vertical, 6)
                                    .background(Theme.surface.opacity(0.9), in: Capsule())
                                    .padding(8).allowsHitTesting(false).transition(.opacity)
                            }
                        }
                        .animation(.default, value: screen.lag >= 300)
                }
            }
            let keys = KeyboardPanel(remote: remote, layout: layout, editing: false, autofocus: true) { sessionKeys = false }
            let column = VStack(spacing: 8) {
                sessionButtons(.sessionTop, tall: true)
                // The free room between the two button places scrolls the Mac, when it is long enough for a thumb.
                GeometryReader { room in if room.size.height >= 110 { ScrollStrip(remote: remote).disabled(edit).opacity(edit ? 0.35 : 1) } }
                    .onGeometryChange(for: Bool.self) { $0.size.height >= 110 } action: { columnStrip = $0 }
                sessionButtons(.session, tall: true)
                endButton.frame(height: 52).disabled(edit).opacity(edit ? 0.35 : 1)
            }
            // Clear of the camera: at the top of the column, or at its bottom when the folded phone is turned one way.
            .padding(.top, inColumn ? 84 : landscape ? 16 : 0).padding(.bottom, inColumn && landscape ? 84 : landscape ? 16 : 0)
            HStack(spacing: 8) {
                if lead { column.frame(width: geo.safeAreaInsets.leading - 14) }
                if landscape {
                    // The picture is the trackpad: all of the screen is for the Mac.
                    ZStack(alignment: .top) {
                        picture.frame(maxWidth: .infinity, maxHeight: .infinity).onGeometryChange(for: CGSize.self) { $0.size } action: { screenSlot = $0 }
                        if !edit { Trackpad(remote: remote).accessibilityLabel("Trackpad") }
                        if sessionKeys { keys.padding(8).background(Theme.ground.opacity(0.92), in: RoundedRectangle(cornerRadius: 12, style: .continuous)) }
                    }
                } else {
                    // Half open like a laptop: the picture ends at the fold and the trackpad starts after it.
                    let laptop = halfOpen && !inColumn
                    let fold = (geo.size.height + geo.safeAreaInsets.top + geo.safeAreaInsets.bottom) / 2 - geo.safeAreaInsets.top
                    VStack(spacing: laptop ? 16 : 8) {
                        // The picture gets a fixed part, so the Mac can make a screen of that shape. The rest is the trackpad.
                        picture.frame(maxWidth: .infinity).frame(height: laptop ? fold - 6 - 8 : (geo.size.height * 0.6).rounded())
                            .onGeometryChange(for: CGSize.self) { $0.size } action: { screenSlot = $0 }
                        if sessionKeys {
                            keys.frame(maxHeight: .infinity, alignment: .top)
                        } else {
                            ZStack {
                                RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Theme.surface)
                                RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(Theme.line)
                                Text("Trackpad").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text.opacity(0.8)).accessibilityHidden(true)
                                Trackpad(remote: remote).accessibilityLabel("Trackpad")
                                // With the system column, the strip is in the column when it has room there.
                                if !inColumn || !columnStrip { ScrollStrip(remote: remote).frame(width: 48).padding(8).frame(maxWidth: .infinity, alignment: .trailing) }
                            }
                            .disabled(edit).opacity(edit ? 0.35 : 1)
                        }
                        if !inColumn { HStack(spacing: 8) { endButton.disabled(edit).opacity(edit ? 0.35 : 1); sessionButtons(.sessionTop, tall: false); sessionButtons(.session, tall: false) }.frame(height: 52) }
                    }
                }
                if trail { column.frame(width: geo.safeAreaInsets.trailing - 14) } else if !lead && landscape { column.frame(width: 64) }
            }
            .buttonStyle(.plain)
            .modifier(PadReorder(editing: edit, layout: layout))
            .padding(.leading, lead ? 8 : 6).padding(.trailing, trail ? 8 : 6).padding(.vertical, landscape ? 4 : 6)
            // Turned, the picture also uses the strip of the home bar. The bar hides by itself. ignoresSafeArea did not grow the row here, so the height is set.
            .frame(height: landscape ? geo.size.height + geo.safeAreaInsets.top + geo.safeAreaInsets.bottom : nil)
            .offset(y: landscape ? -geo.safeAreaInsets.top : 0)
            .ignoresSafeArea(.container, edges: lead ? .leading : trail ? .trailing : [])
        }
        .background(Theme.ground.ignoresSafeArea())
        // The remote under this view is not for VoiceOver while this view shows.
        .accessibilityAddTraits(.isModal)
        .ignoresSafeArea(.keyboard)
        // The time and Wi-Fi go away. The system still keeps its column on a Duo, so the buttons use it.
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        // The first swipe from the bottom only shows the home bar, so a move on the picture does not leave the app.
        .defersSystemGestures(on: .bottom)
        .modifier(HingeWatch(halfOpen: $halfOpen))
        // After the layout is still for a moment (a fold or a turn passes many sizes), ask the Mac for a screen of this shape.
        .task(id: "\(screenSlot) \(screenScale) \(screenSession) \(screenFast)") {
            guard screenSession, screenSlot.width > 100, (try? await Task.sleep(for: .milliseconds(500))) != nil else { return }
            // Before the size: the Mac makes its screen for this rate.
            remote.send(.screenFrames(screenFast ? 120 : 60))
            // A Mac desktop under 800 points wide is too small to use, so a small room gets more Mac points for each phone point.
            let scale = screenScale == 0 ? 0 : max(screenScale, 800 / screenSlot.width)
            remote.send(.screenSize(width: Int(screenSlot.width * scale), height: Int(screenSlot.height * scale)))
            Log.add("screen room \(Int(screenSlot.width)) x \(Int(screenSlot.height)), asked \(Int(screenSlot.width * scale)) x \(Int(screenSlot.height * scale))")
            sizeSent = true
            watchScreen()
        }
    }

    /// Hold to end: a touch that only brushes the button must not close the Mac screen.
    private var endButton: some View {
        HoldToEnd(reduceMotion: reduceMotion) {
            withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) { screenSession = false; sessionKeys = false }
        }
    }

    /// What is in the place of the Mac picture in edit mode. Its free room has the add menus.
    private var sessionPlaceholder: some View {
        VStack(spacing: 12) {
            Image(systemName: "display").font(.largeTitle).foregroundStyle(Theme.muted).accessibilityHidden(true)
            Text("The Mac screen shows here").font(.subheadline.weight(.semibold))
            Text("Hold and drag a button to move it.").font(.caption).foregroundStyle(Theme.muted)
            HStack(spacing: 8) {
                PadAddMenu(layout: layout, place: .sessionTop, buttons: layout.unused(in: .sessionTop), title: "Add to the top")
                PadAddMenu(layout: layout, place: .session, buttons: layout.unused(in: .session), title: "Add to the bottom")
            }
            .frame(maxWidth: 360).frame(height: 44)
            HStack(spacing: 8) {
                Button { editScreen = false; Haptic.tap() } label: {
                    Text("Remote").font(.subheadline.weight(.semibold)).padding(.horizontal, 14).frame(height: 44)
                        .background(Theme.surface, in: Capsule()).overlay(Capsule().stroke(Theme.line))
                }
                .accessibilityLabel("Edit the remote")
                Button { editing = false; Haptic.success() } label: {
                    Text("Done").font(.subheadline.weight(.bold)).padding(.horizontal, 18).frame(height: 44)
                        .foregroundStyle(Theme.ground).background(Theme.text, in: Capsule())
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.line, style: StrokeStyle(lineWidth: 1.5, dash: [6, 4])))
    }

    /// The buttons the user selected for the top or the bottom of this view. In edit mode they are tiles to drag.
    @ViewBuilder private func sessionButtons(_ place: PadPlace, tall: Bool) -> some View {
        let edit = editing && editScreen
        let list = layout[place].filter { edit || !shown([PadEntry(button: $0.button.remoteForm)], keyboard: true).isEmpty }
        if !list.isEmpty {
            // Its own stack: buttons that can be dragged must be the only content of their container.
            let stack = tall ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
            stack {
                entries(PadSpot(place: place), list) { entry in
                    let button = entry.button.remoteForm
                    Group {
                        if edit {
                            PadEditTile(entry: entry, layout: layout)
                        } else if button.id == PadButton.keyboard.id {
                            Button { sessionKeys.toggle(); Haptic.tap() } label: { PadCap(title: "Keys", symbol: "keyboard") }
                                .accessibilityLabel(sessionKeys ? "Hide the keyboard" : "Keyboard")
                        } else if button.id == PadButton.rightClick.id {
                            Button { remote.click(.right); Haptic.tap() } label: { PadCap(title: "Right", symbol: "cursorarrow.click.2") }
                                .accessibilityLabel("Right click")
                        } else {
                            padButton(button, keyboard: true)
                        }
                    }
                    .frame(height: tall ? (button.id == PadButton.talk.id ? 84 : 52) : nil)
                }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Group { if remote.connected { Circle().fill(Theme.ok).frame(width: 8, height: 8) } else { ProgressView().controlSize(.mini) } }
                .frame(width: 12).accessibilityHidden(true)
            // Two lines, so the name keeps its room when the header also has the Cast button.
            VStack(alignment: .leading, spacing: 1) {
                Text(remote.hello?.name ?? remote.link?.name ?? "Mac").font(.subheadline.weight(.semibold)).lineLimit(1)
                if remote.connected { LatencyText(stats: remote.stats, away: remote.away) } else { Text(remote.busy ? "Another phone controls this Mac" : "Searching for your Mac…").font(.caption).foregroundStyle(Theme.muted).lineLimit(1) }
            }
            .layoutPriority(-1)
            Spacer(minLength: 8)
            // Changed seldom, so it is at the top and not in the thumb area.
            if let module, modules.count > 1 {
                Menu {
                    Picker("Voice module", selection: Binding(get: { module.id }, set: { moduleID = $0; Haptic.tick() })) {
                        ForEach(modules) { Text($0.name).tag($0.id) }
                    }
                } label: {
                    // Only the symbol: the talk button shows the name of the module.
                    Image(systemName: "mic.fill").frame(width: 44, height: 44)
                        .background(Theme.surface, in: Circle()).overlay(Circle().stroke(Theme.line))
                }
                .disabled(talking)
                .accessibilityLabel("Voice module, \(module.name)")
            }
            if screenOn {
                Button {
                    // With remote desktop off on the Mac, the status line says what to turn on.
                    if remote.hello?.screenPort != nil { withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) { screenSession = true } }
                    Haptic.firm()
                } label: {
                    Image(systemName: "display").frame(width: 44, height: 44)
                        .foregroundStyle(remote.hello?.screenPort == nil ? Theme.muted : Theme.onPoint)
                        .background(remote.hello?.screenPort == nil ? Theme.surface : Theme.point, in: Circle())
                        .overlay(Circle().stroke(Theme.line))
                }
                .accessibilityLabel("Mac screen")
            }
            if remote.hello?.canCast == true {
                let on = remote.hello?.casting == true
                Button { remote.send(.cast(on: !on)); Haptic.firm() } label: {
                    Image(systemName: "airplayvideo").frame(width: 44, height: 44)
                        .foregroundStyle(on ? Theme.ground : Theme.text)
                        .background(on ? Theme.text : Theme.surface, in: Circle())
                        .overlay(Circle().stroke(Theme.line))
                }
                .accessibilityLabel(on ? "Stop casting" : "Cast to Apple TV")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
            Button { showSettings = true } label: {
                Image(systemName: "slider.horizontal.3").frame(width: 44, height: 44)
                    .background(Theme.surface, in: Circle()).overlay(Circle().stroke(Theme.line))
            }
            .accessibilityLabel("Settings")
        }
        .buttonStyle(.plain)
    }

    private var trackpad: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Theme.surface)
            RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(pointing ? Theme.point : Theme.line)
            if pointing {
                VStack(spacing: 10) {
                    PointerRing(pointer: pointer, still: reduceMotion)
                    Text("Pointer on").font(.subheadline.weight(.semibold))
                    Text(pointLocked ? "Turn your wrist. Tap here to click.\nTap the button to stop." : "Turn your wrist. Release to stop.").multilineTextAlignment(.center).font(.footnote).foregroundStyle(Theme.muted)
                }
                .accessibilityElement(children: .combine)
            } else {
                VStack(spacing: 10) {
                    Text("Trackpad").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text.opacity(0.8))
                    Text("Move with one finger. Tap to click.\nTap, then move, to drag.")
                        .font(.footnote).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
                }
                .accessibilityHidden(true)
            }
            Trackpad(remote: remote)
                .accessibilityLabel("Trackpad")
                .accessibilityHint("Move with one finger. Tap to click. Tap, then move, to drag.")
                .accessibilityAction(named: "Click") { remote.click(.left) }
                .accessibilityAction(named: "Right click") { remote.click(.right) }
        }
        .overlay(alignment: .topLeading) {
            if !editing {
                Button {
                    withAnimation(reduceMotion ? nil : .snappy(duration: 0.32)) { padFull.toggle() }
                    Haptic.tap()
                } label: {
                    Image(systemName: padFull ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                        .font(.footnote.weight(.bold)).foregroundStyle(Theme.text)
                        .frame(width: 36, height: 36).background(Theme.raised, in: Circle()).overlay(Circle().stroke(Theme.line))
                        .frame(width: 52, height: 52).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(padFull ? "Small trackpad" : "Full screen trackpad")
            }
        }
    }

    /// On the top edge of the trackpad in edit mode: drag it up or down to change the trackpad height.
    /// It changes the same value as "Controls height" in Settings.
    private func resizeHandle(base: CGFloat) -> some View {
        VStack(spacing: 6) {
            Capsule().fill(Theme.ok).frame(width: 64, height: 6)
            Label("Drag to resize", systemImage: "arrow.up.and.down").font(.caption.weight(.semibold)).foregroundStyle(Theme.ok)
        }
        .frame(maxWidth: .infinity, minHeight: 64, alignment: .top)
        .padding(.top, 8)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .global)
                .onChanged { drag in
                    let start = reachStart ?? reach
                    reachStart = start
                    // Up makes the trackpad taller.
                    reach = min(1, max(0.55, start - drag.translation.height / max(base, 1)))
                }
                .onEnded { _ in reachStart = nil; Haptic.tick() }
        )
        .accessibilityElement()
        .accessibilityLabel("Trackpad height")
        .accessibilityValue("\(Int(reach * 100)) percent")
        .accessibilityAdjustableAction { direction in
            reach = min(1, max(0.55, reach + (direction == .increment ? 0.05 : -0.05)))
        }
    }

    /// Shown in place of the header in edit mode.
    private func editBar(compact: Bool) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Edit buttons").font(.subheadline.weight(.semibold))
                Text("Hold and drag to move, also to another line. Tap for wide.").font(.caption).foregroundStyle(Theme.muted).lineLimit(2).minimumScaleFactor(0.7)
            }
            Spacer(minLength: 4)
            // Folded, the keyboard view is a screen of its own.
            if compact {
                Button { showKeys.toggle(); Haptic.tap() } label: {
                    Text(showKeys ? "Remote" : "Keyboard").font(.subheadline.weight(.semibold)).padding(.horizontal, 14).frame(height: 44)
                        .background(Theme.surface, in: Capsule()).overlay(Capsule().stroke(Theme.line))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(showKeys ? "Edit the remote" : "Edit the keyboard view")
            }
            if screenOn {
                Button { editScreen = true; Haptic.tap() } label: {
                    Image(systemName: "display").font(.subheadline.weight(.semibold)).frame(width: 44, height: 44)
                        .background(Theme.surface, in: Circle()).overlay(Circle().stroke(Theme.line))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Edit the Mac screen view")
            }
            Button { editing = false; Haptic.success() } label: {
                Text("Done").font(.subheadline.weight(.bold)).padding(.horizontal, 18).frame(height: 44)
                    .foregroundStyle(Theme.ground).background(Theme.text, in: Capsule())
            }
            .buttonStyle(.plain)
        }
    }

    /// A row of the buttons the user selected, above or below the trackpad. The last one is nearest the thumb.
    private func padRow(_ place: PadPlace, height: CGFloat, keyboard: Bool) -> some View {
        PadLines(layout: layout, place: place, height: height, editing: editing, shown: { shown($0, keyboard: keyboard) }) { padButton($0.button, keyboard: keyboard) }
    }

    /// The scroll strip with the buttons the user put above and below it.
    private var stripColumn: some View {
        VStack(spacing: 8) {
            if editing { PadAddMenu(layout: layout, place: .stripTop, buttons: layout.unused(in: .stripTop)).frame(height: 36) }
            stripStack(.stripTop)
            ScrollStrip(remote: remote).disabled(editing).opacity(editing ? 0.35 : 1)
            stripStack(.stripBottom)
            if editing { PadAddMenu(layout: layout, place: .stripBottom, buttons: layout.unused(in: .stripBottom)).frame(height: 36) }
        }
        .buttonStyle(.plain)
    }

    /// Its own stack: buttons that can be dragged must be the only content of their container.
    @ViewBuilder private func stripStack(_ place: PadPlace) -> some View {
        let shown = shown(layout[place], keyboard: !showKeys)
        if !shown.isEmpty {
            VStack(spacing: 8) {
                entries(PadSpot(place: place), shown) { entry in
                    tile(entry, keyboard: true).frame(height: (entry.id == PadButton.talk.id ? 84 : 48) * (entry.wide ? 1.6 : 1))
                }
            }
        }
    }

    /// The buttons of a place that have something to show now. Edit mode shows all of them.
    private func shown(_ entries: [PadEntry], keyboard: Bool) -> [PadEntry] {
        entries.filter { entry in
            if editing { return true }
            switch entry.id {
            case PadButton.talk.id: return module != nil
            case PadButton.stopVoice.id: return module?.canCancel == true
            // Not shown where the keys are on screen already.
            case PadButton.keyboard.id: return keyboard
            default: return true
            }
        }
    }

    /// They can be dragged only in edit mode.
    @ViewBuilder private func entries(_ spot: PadSpot, _ shown: [PadEntry], @ViewBuilder content: @escaping (PadEntry) -> some View) -> some View {
        if editing {
            ForEach(shown) { content($0) }.reorderable(collectionID: spot)
        } else {
            ForEach(shown) { content($0) }
        }
    }

    @ViewBuilder private func tile(_ entry: PadEntry, keyboard: Bool) -> some View {
        if editing { PadEditTile(entry: entry, layout: layout) } else { padButton(entry.button, keyboard: keyboard) }
    }

    /// `keyboard` is false where the keys are on screen already: then the Keyboard button is not shown.
    @ViewBuilder private func padButton(_ button: PadButton, keyboard: Bool) -> some View {
        switch button.id {
        case PadButton.talk.id:
            if let module { talkButton(module, icon: talking ? "waveform" : "mic.fill") }
        case PadButton.stopVoice.id:
            if let module, module.canCancel {
                Button { remote.send(.voiceCancel(id: module.id)); endTalk(); Haptic.firm() } label: { padLabel("Stop", caption: module.name) }
                    .accessibilityLabel("Stop \(module.name)")
            }
        case PadButton.keyboard.id:
            if keyboard { Button { showKeys = true; Haptic.tap() } label: { padLabel("Keyboard") } }
        case PadButton.rightClick.id:
            Button { remote.click(.right); Haptic.tap() } label: { padLabel("Right click") }
        default:
            RepeatButton { isRepeat in
                if isRepeat, button.once { return }
                remote.send(button.system.map { .system($0) } ?? .key(code: button.code, modifiers: button.modifiers))
            } label: { PadCap(title: button.cap, symbol: button.symbol) }
                .accessibilityLabel(button.name)
        }
    }

    private func padLabel(_ title: String, caption: String? = nil) -> some View { PadCap(title: title, caption: caption) }

    private func talkButton(_ module: VoiceModuleInfo, icon: String? = nil) -> some View {
        HoldButton(
            title: module.hold ? "Hold to talk" : "Tap to talk", subtitle: module.hold ? "\(module.name) · tap to lock" : module.name,
            activeTitle: "Listening", activeSubtitle: talkLocked || !module.hold ? "Tap to stop" : "Release to stop",
            tint: Theme.talk, onTint: Theme.onTalk, isOn: talking, pressToggles: true, level: MicLevel.shared, icon: icon,
            press: {
                // A press while it listens (locked) stops it. The release of that press must do nothing.
                if talking { endTalk(); skipRelease = true } else { skipRelease = false; beginTalk(module); talkStart = Date() }
            },
            release: {
                if skipRelease { skipRelease = false; return }
                // A long press is push-to-talk. A quick tap locks it on until the next tap.
                if module.hold, Date().timeIntervalSince(talkStart) >= 0.3 { endTalk() } else if talking { talkLocked = true; Haptic.tick() }
            }
        )
    }

    private var statusLine: some View {
        Text(status ?? "").font(.footnote.weight(.medium)).foregroundStyle(Theme.muted)
            .multilineTextAlignment(.center)
            // A long dictated phrase shows its newest words.
            .lineLimit(2).truncationMode(.head)
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.line))
            .shadow(color: .black.opacity(0.3), radius: 12, y: 4)
            .accessibilityAddTraits(.updatesFrequently)
    }

    /// Point is wider and on the right: it is the button the right thumb uses most.
    private var holdRow: some View {
        GeometryReader { row in
            HStack(spacing: 8) {
                if let module, !talkMoved { talkButton(module).frame(width: pointOn ? (row.size.width - 8) * 0.42 : nil) }
                if pointOn { HoldButton(
                    title: "Hold to point", subtitle: "Tap to click",
                    activeTitle: pointLocked ? "Pointer locked" : "Pointing", activeSubtitle: pointLocked ? "Tap to stop" : "Release to stop · slide up to lock",
                    tint: Theme.point, onTint: Theme.onPoint, isOn: pointing, pressToggles: false,
                    slideUp: {
                        guard pointing, !pointLocked else { return }
                        pointLocked = true
                        pointer.pauseWhenFlat = true
                        Haptic.talkOn()
                    },
                    press: {
                        if pointLocked { skipPointRelease = true; stopPointing(click: false); Haptic.talkOff() } else { startPointing() }
                    },
                    release: {
                        if skipPointRelease { skipPointRelease = false } else if !pointLocked { stopPointing(click: true) }
                    }
                ) }
            }
        }
        .frame(height: 108)
    }

    /// Only problems and messages. The talk and point buttons show their own state.
    private var status: String? {
        // The header shows the state of the connection.
        if !remote.connected { return nil }
        if remote.hello?.inputAllowed == false { return "On the Mac, allow Accessibility for Wingdee Helper" }
        if screenOn, remote.hello?.screenPort == nil { return "Mac screen: on the Mac, turn on Allow remote desktop in the Wingdee Helper settings" }
        return notice ?? (heard.isEmpty ? nil : heard)
    }

    // MARK: Actions

    private func startPointing() {
        guard !pointing else { return }
        pointing = true
        pointStart = Date()
        // The pointer uses the same wrist: no send gesture while it is on.
        sendGesture.stop()
        pointer.start(remote: remote)
    }

    private func stopPointing(click: Bool) {
        guard pointing else { return }
        pointing = false
        pointLocked = false
        pointer.stop()
        // A short press is a click, not a move.
        if click, Date().timeIntervalSince(pointStart) < 0.25 { remote.click(.left); Haptic.tap() }
    }

    private func beginTalk(_ module: VoiceModuleInfo) {
        guard !talking, remote.connected else { return }
        sendGesture.stop()
        cancelSend()
        if module.id == Dictation.module.id {
            talkingModule = module
            dictation.start(remote: remote, heard: { heard = $0 }) { problem in
                // Also runs when the recognizer ends by itself, with no problem.
                if talkingModule?.id == Dictation.module.id { talkingModule = nil; talkLocked = false }
                if let problem { show(problem) }
            }
            return
        }
        if module.usesMic, remote.hello?.micReady == false {
            show("The voice driver is not ready. Open the setup guide on the Mac.")
            return
        }
        talkingModule = module
        remote.send(.voice(id: module.id, on: true))
        if module.usesMic {
            mic.start(send: { [remote] in remote.audio($0) }, failed: {
                endTalk()
                show("Allow the microphone for Wingdee in iPhone Settings")
            })
        }
    }

    /// The phone came near the face. Talk starts if it stays there, and stops when it leaves.
    private func raise() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            // 0.3 s: a hand that passes over the sensor is not a raise.
            guard UIDevice.current.proximityState, !talking, let module else { return }
            // The phone at the mouth is not a pointer.
            stopPointing(click: false)
            beginTalk(module)
            guard talking else { return }
            raised = true
            Haptic.talkOn()
            Task { @MainActor in
                // A phone in a pocket or face down also covers the sensor. No voice for 10 s: stop.
                var quiet = 0
                while raised, quiet < 20 {
                    try? await Task.sleep(for: .milliseconds(500))
                    quiet = MicLevel.shared.target > 0.3 ? 0 : quiet + 1
                }
                if raised { raised = false; endTalk(); Haptic.talkOff() }
            }
        }
    }

    private func endTalk() {
        talkLocked = false
        guard let module = talkingModule else { return }
        talkingModule = nil
        watchForSend()
        if module.id == Dictation.module.id { dictation.stop(); return }
        mic.stop()
        remote.send(.voice(id: module.id, on: false))
    }

    /// After a talk, a push of the phone with a sudden stop sends Enter. The person sets for how long: some read the text on the Mac first.
    /// It ends at the next talk, with the pointer, and when Enter is sent.
    private func watchForSend() {
        guard pushToSend, voiceOn, remote.connected else { return }
        // Not at once: the move that takes the phone away from the mouth is not the gesture.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            guard !talking, !pointing, sending == nil else { return }
            sendGesture.watch(for: UserDefaults.standard.double(forKey: "pushWindow")) {
                sendGesture.stop()
                Haptic.talkOn()
                // The countdown is also the time the Mac needs to get the last words of the talk.
                sending = Task { @MainActor in
                    try? await Task.sleep(for: .seconds(SendCountdown.seconds))
                    guard !Task.isCancelled else { return }
                    sending = nil
                    guard remote.connected else { return }
                    remote.send(.key(code: 36, modifiers: []))
                    Haptic.success()
                }
            }
        }
    }

    private func cancelSend() {
        sending?.cancel()
        sending = nil
    }

    private func show(_ text: String) {
        notice = text
        Haptic.error()
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { if notice == text { notice = nil } }
    }
}

private struct LatencyText: View {
    @ObservedObject var stats: LinkStats
    var away = false

    var body: some View {
        Text((away ? "Tailscale · " : "") + (stats.latencyMs.map { "\($0) ms" } ?? " ")).font(.caption).foregroundStyle(Theme.muted).monospacedDigit().lineLimit(1)
    }
}

private struct PointerRing: View {
    @ObservedObject var pointer: Pointer
    let still: Bool

    var body: some View {
        ZStack {
            Circle().stroke(Theme.point, lineWidth: 2).frame(width: 132, height: 132)
            // The dot follows the wrist directly: no animation between samples.
            Circle().fill(Theme.point).frame(width: 22, height: 22).offset(still ? .zero : pointer.dot)
        }
    }
}

private struct Waveform: View {
    let animated: Bool
    @State private var up = false

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<5, id: \.self) { index in
                Capsule().fill(Theme.talk).frame(width: 3, height: 18)
                    .scaleEffect(y: animated ? (up ? 1 : 0.3) : 0.7)
                    .animation(animated ? .easeInOut(duration: 0.35).repeatForever().delay(Double(index) * 0.12) : nil, value: up)
            }
        }
        .onAppear { up = true }
    }
}

/// Tells if the Duo is half open, like a laptop. The hinge API starts with iOS 27.1.
private struct HingeWatch: ViewModifier {
    @Binding var halfOpen: Bool

    func body(content: Content) -> some View {
        if #available(iOS 27.1, *) {
            content.onHingeChange { _, new in halfOpen = new.hinge?.status == .partiallyOpen }
        } else {
            content
        }
    }
}

private struct HoldToEnd: View {
    let reduceMotion: Bool
    let action: () -> Void
    @State private var holding = false
    private let time = 0.6

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        Text(holding ? "Hold" : "End").font(.subheadline.weight(.bold)).foregroundStyle(Theme.onTalk)
            .contentTransition(.opacity)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Theme.talk.opacity(0.55)
                        // Fills while the finger is down. A release before the end empties it fast.
                        Theme.talk.frame(width: holding ? geo.size.width : 0)
                            .animation(holding && !reduceMotion ? .linear(duration: time) : .snappy(duration: 0.15), value: holding)
                    }
                }
            }
            .clipShape(shape)
            .scaleEffect(holding && !reduceMotion ? 0.96 : 1)
            .animation(.snappy(duration: 0.15), value: holding)
            .contentShape(shape)
            .onLongPressGesture(minimumDuration: time, maximumDistance: 40) {
                Haptic.firm()
                action()
            } onPressingChanged: { down in
                holding = down
                if down { Haptic.prepare(); Haptic.tick() }
            }
            .accessibilityElement()
            .accessibilityLabel("End the Mac screen")
            .accessibilityHint("Hold to end")
            .accessibilityAddTraits(.isButton)
            // VoiceOver and Switch Control cannot hold: one activation ends.
            .accessibilityAction { Haptic.firm(); action() }
    }
}
