import SwiftUI
import WingdeeKit

/// The one screen: trackpad, the two hold buttons, keyboard, voice module, cast.
struct RemoteView: View {
    @EnvironmentObject var remote: Remote
    @StateObject private var pointer = Pointer()
    @State private var mic = Mic()
    @State private var pointing = false
    @State private var pointStart = Date()
    @State private var talkingModule: VoiceModuleInfo?
    @State private var notice: String?
    @State private var showKeys = false
    @State private var showSettings = false
    @AppStorage("voiceModule") private var moduleID = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase

    private var modules: [VoiceModuleInfo] { remote.hello?.modules ?? [] }
    private var module: VoiceModuleInfo? { modules.first { $0.id == moduleID } ?? modules.first }
    private var talking: Bool { talkingModule != nil }

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width >= 600
            // Duo closed: the status bar is a column on the right. The scroll strip goes below it, under the right thumb.
            let side = geo.safeAreaInsets.trailing
            let stripInColumn = side >= 60
            HStack(spacing: 12) {
                if wide {
                    // Duo open: the right side stays the same as closed. The left side has the keys.
                    KeyboardPanel(remote: remote, autofocus: false)
                        .frame(maxHeight: .infinity, alignment: .top)
                }
                VStack(spacing: 12) {
                    header
                    HStack(spacing: 8) {
                        if showKeys && !wide {
                            KeyboardPanel(remote: remote, autofocus: true) { showKeys = false }
                                .frame(maxHeight: .infinity, alignment: .top)
                        } else {
                            trackpad
                        }
                        if !stripInColumn && !(showKeys && !wide) { ScrollStrip(remote: remote).frame(width: 52) }
                    }
                    controls(keyboardButton: !wide)
                }
                if stripInColumn {
                    ScrollStrip(remote: remote)
                        .frame(width: side - 14)
                        .padding(.top, max(0, 170 - geo.safeAreaInsets.top))
                }
            }
            .padding(.leading, 16).padding(.trailing, stripInColumn ? 8 : 16).padding(.bottom, 12).padding(.top, 8)
            .ignoresSafeArea(.container, edges: stripInColumn ? .trailing : [])
        }
        // The software keyboard covers the lower buttons. It must not push the layout together.
        .ignoresSafeArea(.keyboard)
        .foregroundStyle(Theme.text)
        .background(Theme.ground.ignoresSafeArea())
        .sheet(isPresented: $showSettings) { SettingsSheet() }
        .onChange(of: remote.connected) { _, connected in
            if connected { Haptic.success() } else { Haptic.warning(); stopPointing(click: false); talkingModule = nil; mic.stop() }
        }
        // The system can take a touch away with no "ended" event. Do not leave the pointer or the microphone on.
        .onChange(of: phase) { _, phase in
            if phase != .active { stopPointing(click: false); endTalk() }
        }
        .onDisappear { pointer.stop(); mic.stop() }
    }

    // MARK: Parts

    private var header: some View {
        HStack(spacing: 8) {
            Circle().fill(remote.connected ? Theme.ok : Theme.muted).frame(width: 8, height: 8).accessibilityHidden(true)
            Text(remote.hello?.name ?? remote.link?.name ?? "Mac").font(.subheadline.weight(.semibold)).lineLimit(1)
            Text(remote.connected ? (remote.latencyMs.map { "\($0) ms" } ?? "") : "Searching…")
                .font(.footnote).foregroundStyle(Theme.muted)
            Spacer(minLength: 8)
            if remote.hello?.canCast == true {
                let on = remote.hello?.casting == true
                Button { remote.send(.cast(on: !on)); Haptic.firm() } label: {
                    Label(on ? "Casting" : "Cast", systemImage: "airplayvideo").font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14).frame(height: 44)
                        .foregroundStyle(on ? Theme.ground : Theme.text)
                        .background(on ? Theme.text : Theme.surface, in: Capsule())
                        .overlay(Capsule().stroke(Theme.line))
                }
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
                    ZStack {
                        Circle().stroke(Theme.point, lineWidth: 2).frame(width: 132, height: 132)
                        // The dot follows the wrist directly: no animation between samples.
                        Circle().fill(Theme.point).frame(width: 22, height: 22)
                            .offset(reduceMotion ? .zero : pointer.dot)
                    }
                    Text("Pointer on").font(.subheadline.weight(.semibold))
                    Text("Turn your wrist. Release to stop.").font(.footnote).foregroundStyle(Theme.muted)
                }
                .accessibilityElement(children: .combine)
            } else {
                VStack(spacing: 10) {
                    Text("Trackpad").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text.opacity(0.8))
                    Text("Move with one finger. Tap to click.\nPress and hold to drag.")
                        .font(.footnote).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
                }
                .accessibilityHidden(true)
            }
            Trackpad(remote: remote)
                .accessibilityLabel("Trackpad")
                .accessibilityHint("Move with one finger. Tap to click. Press and hold to drag.")
                .accessibilityAction(named: "Click") { remote.click(.left) }
                .accessibilityAction(named: "Right click") { remote.click(.right) }
        }
    }

    private func controls(keyboardButton: Bool) -> some View {
        VStack(spacing: 12) {
            // Fixed height: the buttons below never move when the status changes.
            HStack(spacing: 10) {
                if talking { Waveform(animated: !reduceMotion).accessibilityHidden(true) }
                Text(status).font(.footnote.weight(.medium))
                    .foregroundStyle(talking ? Theme.talk : pointing ? Theme.point : Theme.muted)
            }
            .frame(height: 28)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.updatesFrequently)

            // Right-hand order: the most used button is last, next to the thumb.
            HStack(spacing: 8) {
                if let module {
                    if module.canCancel {
                        Button { remote.send(.voiceCancel(id: module.id)); endTalk(); Haptic.firm() } label: { smallLabel("Stop", caption: module.name) }
                            .accessibilityLabel("Stop \(module.name)")
                    }
                    if modules.count > 1 {
                        Menu {
                            ForEach(modules) { item in Button(item.name) { moduleID = item.id; Haptic.tick() } }
                        } label: { smallLabel(module.name, caption: "Voice") }
                        .accessibilityLabel("Voice module, \(module.name)")
                    }
                }
                small("Right click") { remote.click(.right) }
                if keyboardButton { small(showKeys ? "Trackpad" : "Keyboard") { showKeys.toggle() } }
            }
            .buttonStyle(.plain)

            HStack(spacing: 8) {
                if let module {
                    HoldButton(
                        title: module.hold ? "Hold to talk" : "Tap to talk", subtitle: module.name, activeTitle: "Listening",
                        activeSubtitle: module.hold ? "Release to stop" : "Tap to stop",
                        tint: Theme.talk, onTint: Theme.onTalk, isOn: talking, pressToggles: !module.hold,
                        press: { module.hold ? beginTalk(module) : (talking ? endTalk() : beginTalk(module)) },
                        release: { if module.hold { endTalk() } }
                    )
                }
                HoldButton(
                    title: "Hold to point", subtitle: "Tap to click", activeTitle: "Pointing", activeSubtitle: "Release to stop",
                    tint: Theme.point, onTint: Theme.onPoint, isOn: pointing, pressToggles: false,
                    press: startPointing, release: { stopPointing(click: true) }
                )
            }
        }
    }

    private var status: String {
        if !remote.connected { return remote.busy ? "Another phone controls this Mac" : "Searching for your Mac on this Wi-Fi" }
        if remote.hello?.inputAllowed == false { return "On the Mac, allow Accessibility for Wingdee Helper" }
        if let notice { return notice }
        if let talkingModule { return "\(talkingModule.name) hears your phone" }
        if pointing { return "Tap the button for a click" }
        if remote.hello?.casting == true { return "Casting" }
        return module.map { "\($0.name) ready" } ?? "Connected"
    }

    private func small(_ title: String, action: @escaping () -> Void) -> some View {
        Button { action(); Haptic.tap() } label: { smallLabel(title, caption: nil) }
    }

    private func smallLabel(_ title: String, caption: String?) -> some View {
        VStack(spacing: 2) {
            if let caption { Text(caption).font(.caption2.weight(.medium)).foregroundStyle(Theme.muted) }
            Text(title).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, minHeight: 52)
        .foregroundStyle(Theme.text)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.line))
    }

    // MARK: Actions

    private func startPointing() {
        guard !pointing else { return }
        pointing = true
        pointStart = Date()
        pointer.start(remote: remote)
    }

    private func stopPointing(click: Bool) {
        guard pointing else { return }
        pointing = false
        pointer.stop()
        // A short press is a click, not a move.
        if click, Date().timeIntervalSince(pointStart) < 0.25 { remote.click(.left); Haptic.tap() }
    }

    private func beginTalk(_ module: VoiceModuleInfo) {
        guard !talking, remote.connected else { return }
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

    private func endTalk() {
        guard let module = talkingModule else { return }
        talkingModule = nil
        mic.stop()
        remote.send(.voice(id: module.id, on: false))
    }

    private func show(_ text: String) {
        notice = text
        Haptic.error()
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { if notice == text { notice = nil } }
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
