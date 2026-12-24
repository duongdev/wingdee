import SwiftUI
import WingdeeKit

/// The one screen: trackpad, the two hold buttons, keyboard, voice module, cast.
struct RemoteView: View {
    @EnvironmentObject var remote: Remote
    @StateObject private var pointer = Pointer()
    @State private var mic = Mic()
    @State private var pointing = false
    @State private var pointStart = Date()
    @State private var talking = false
    @State private var showKeys = false
    @State private var showSettings = false
    @AppStorage("voiceModule") private var moduleID = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var modules: [VoiceModuleInfo] { remote.hello?.modules ?? [] }
    private var module: VoiceModuleInfo? { modules.first { $0.id == moduleID } ?? modules.first }

    var body: some View {
        GeometryReader { geo in
            Group {
                if geo.size.width >= 600 {
                    // Duo open: trackpad on one half, everything else on the other.
                    HStack(spacing: 16) {
                        trackpad
                        VStack(spacing: 12) {
                            header
                            KeyboardPanel(remote: remote, autofocus: false)
                            Spacer(minLength: 0)
                            controls(keyboardButton: false)
                        }
                    }
                } else {
                    VStack(spacing: 12) {
                        header
                        trackpad
                        controls(keyboardButton: true)
                    }
                }
            }
            .padding(.horizontal, 16).padding(.bottom, 12).padding(.top, 8)
        }
        .foregroundStyle(Theme.text)
        .background(Theme.ground.ignoresSafeArea())
        .sheet(isPresented: $showKeys) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Type on the Mac").font(.system(size: 15, weight: .semibold))
                    Spacer()
                    Button("Done") { showKeys = false }.font(.system(size: 14, weight: .bold))
                }
                KeyboardPanel(remote: remote, autofocus: true)
                Spacer(minLength: 0)
            }
            .padding(16)
            .foregroundStyle(Theme.text)
            .presentationDetents([.medium])
            .presentationBackground(Theme.raised)
        }
        .sheet(isPresented: $showSettings) { SettingsSheet() }
        .onChange(of: remote.connected) { _, connected in
            if !connected { stopPointing(click: false); if talking { talking = false; mic.stop() } }
        }
        .onDisappear { pointer.stop(); mic.stop() }
    }

    // MARK: Parts

    private var header: some View {
        HStack(spacing: 8) {
            Circle().fill(remote.connected ? Theme.ok : Theme.muted).frame(width: 8, height: 8).accessibilityHidden(true)
            Text(remote.hello?.name ?? remote.link?.name ?? "Mac").font(.system(size: 15, weight: .semibold)).lineLimit(1)
            Text(remote.connected ? (remote.latencyMs.map { "\($0) ms" } ?? "") : "Searching…")
                .font(.system(size: 13)).foregroundStyle(Theme.muted)
            Spacer(minLength: 8)
            if remote.hello?.canCast == true {
                let on = remote.hello?.casting == true
                Button { remote.send(.cast) } label: {
                    Label(on ? "Casting" : "Cast", systemImage: "airplayvideo").font(.system(size: 14, weight: .semibold))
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
                    Text("Pointer on").font(.system(size: 15, weight: .semibold))
                    Text("Turn your wrist. Release to stop.").font(.system(size: 13)).foregroundStyle(Theme.muted)
                }
                .accessibilityElement(children: .combine)
            } else {
                VStack(spacing: 10) {
                    Text("Trackpad").font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.text.opacity(0.8))
                    Text("Move with one finger. Tap to click.\nScroll with two fingers.")
                        .font(.system(size: 13)).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
                }
                .accessibilityHidden(true)
            }
            Trackpad(remote: remote)
                .accessibilityLabel("Trackpad")
                .accessibilityHint("Move with one finger. Tap to click. Scroll with two fingers.")
                .accessibilityAction(named: "Click") { remote.click(.left) }
                .accessibilityAction(named: "Right click") { remote.click(.right) }
        }
    }

    private func controls(keyboardButton: Bool) -> some View {
        VStack(spacing: 12) {
            // Fixed height: the buttons below never move when the status changes.
            HStack(spacing: 10) {
                if talking { Waveform(animated: !reduceMotion).accessibilityHidden(true) }
                Text(status).font(.system(size: 13, weight: .medium))
                    .foregroundStyle(talking ? Theme.talk : pointing ? Theme.point : Theme.muted)
            }
            .frame(height: 28)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.updatesFrequently)

            HStack(spacing: 8) {
                if keyboardButton { small("Keyboard") { showKeys = true } }
                small("Right click") { remote.click(.right) }
                if let module {
                    if modules.count > 1 {
                        Menu {
                            ForEach(modules) { item in Button(item.name) { moduleID = item.id } }
                        } label: { smallLabel(module.name, caption: "Voice") }
                        .accessibilityLabel("Voice module, \(module.name)")
                    }
                    if module.canCancel {
                        Button { remote.send(.voiceCancel(id: module.id)); endTalk() } label: { smallLabel("Stop", caption: module.name) }
                            .accessibilityLabel("Stop \(module.name)")
                    }
                }
            }
            .buttonStyle(.plain)

            HStack(spacing: 8) {
                HoldButton(
                    title: "Hold to point", subtitle: "Tap to click", activeTitle: "Pointing",
                    tint: Theme.point, onTint: Theme.onPoint, isOn: pointing,
                    press: startPointing, release: { stopPointing(click: true) }
                )
                if let module {
                    HoldButton(
                        title: module.hold ? "Hold to talk" : "Tap to talk", subtitle: module.name, activeTitle: "Listening",
                        tint: Theme.talk, onTint: Theme.onTalk, isOn: talking,
                        press: { module.hold ? beginTalk(module) : (talking ? endTalk() : beginTalk(module)) },
                        release: { if module.hold { endTalk() } }
                    )
                }
            }
        }
    }

    private var status: String {
        if !remote.connected { return "Searching for your Mac on this Wi-Fi" }
        if talking, let module { return "\(module.name) hears your phone" }
        if pointing { return "Tap the button for a click" }
        if remote.hello?.casting == true { return "Casting" }
        return module.map { "\($0.name) ready" } ?? "Connected"
    }

    private func small(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { smallLabel(title, caption: nil) }
    }

    private func smallLabel(_ title: String, caption: String?) -> some View {
        VStack(spacing: 2) {
            if let caption { Text(caption).font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.muted) }
            Text(title).font(.system(size: 14, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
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
        if click, Date().timeIntervalSince(pointStart) < 0.25 { remote.click(.left) }
    }

    private func beginTalk(_ module: VoiceModuleInfo) {
        guard !talking, remote.connected else { return }
        talking = true
        remote.send(.voice(id: module.id, on: true))
        if module.usesMic { mic.start { [remote] in remote.audio($0) } }
    }

    private func endTalk() {
        guard talking, let module else { return }
        talking = false
        mic.stop()
        remote.send(.voice(id: module.id, on: false))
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
