import CoreImage.CIFilterBuiltins
import Network
import SwiftUI
import WingdeeKit

struct SettingsView: View {
    @EnvironmentObject var server: Server
    @Environment(\.openWindow) private var openWindow
    @State private var showPairing = false
    /// The window opens on the tab used last.
    @AppStorage("settingsTab") private var tab = 0
    @AppStorage("privacyScreen") private var privacy = true
    @AppStorage("inputLock") private var inputLock = true
    @AppStorage("lockAtEnd") private var lockAtEnd = true
    @AppStorage("screenSound") private var screenSound = true
    @State private var appleTVs: [String] = []
    @State private var browser: NWBrowser?

    var body: some View {
        // Three tabs by what a person comes for: is it connected, the talk buttons, the Mac screen.
        TabView(selection: $tab) {
            Form { general }.formStyle(.grouped).tabItem { Label("General", systemImage: "gearshape") }.tag(0)
            Form { voice }.formStyle(.grouped).tabItem { Label("Voice", systemImage: "mic") }.tag(1)
            Form { macScreen }.formStyle(.grouped).tabItem { Label("Mac screen", systemImage: "display") }.tag(2)
        }
        .frame(width: 620)
        .fixedSize(horizontal: false, vertical: true)
        .sheet(isPresented: $showPairing) { PairingSheet().environmentObject(server) }
        .onAppear { server.refreshStatus(); browse() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in server.refreshStatus() }
        .onDisappear { browser?.cancel() }
    }

    @ViewBuilder private var general: some View {
        Section("iPhone") {
            LabeledContent("Phone") { status(server.phoneConnected, yes: "Connected", no: "Not connected") }
            if server.keyNotSaved {
                Label("The Keychain did not save the pairing key. After a restart of the helper, pair the phone again with a new key.", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            }
            Button("Pair a phone") { showPairing = true }
        }
        Section("Permissions") {
            LabeledContent("Accessibility") {
                HStack {
                    status(server.accessibility, yes: "Allowed", no: "Not allowed")
                    if !server.accessibility { Button("Allow…") { server.requestAccessibility() } }
                }
            }
            if server.remoteDesktop {
                LabeledContent("Screen Recording") {
                    HStack {
                        status(server.screenAllowed, yes: "Allowed", no: "Not allowed")
                        if !server.screenAllowed { Button("Open settings…") { openScreenRecording() } }
                    }
                }
            }
        }
        Section {
            Picker("Apple TV for the Cast button", selection: $server.castTarget) {
                Text("None (hide Cast)").tag("")
                ForEach(Set(appleTVs + [server.castTarget]).filter { !$0.isEmpty }.sorted(), id: \.self) { Text($0).tag($0) }
            }
        } header: {
            Text("Cast")
        } footer: {
            Text("System Settings opens for about 2 seconds when casting starts or stops.")
        }
        Section {
            Button("Copy debug log") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(Log.text, forType: .string)
            }
            .help("Connection events of this session. No key and no typed text.")
        }
    }

    @ViewBuilder private var voice: some View {
        Section {
            LabeledContent("Voice driver") {
                HStack {
                    status(server.blackHoleLoaded, yes: "Ready", no: "Not ready")
                    if !server.blackHoleLoaded { Button("Setup guide…") { openWindow(id: "setup") } }
                }
            }
        } footer: {
            Text("Only for modules with “Phone microphone” on.")
        }
        Section {
            ForEach($server.modules) { $module in
                ModuleRow(module: $module) { server.modules.removeAll { $0.id == module.id } }
            }
            Button("Add module") { server.modules.append(VoiceModule()) }
        } header: {
            Text("Voice modules")
        } footer: {
            Text("An action is a shortcut (ctrl+space), a sequence (esc esc) or a URL (spokenly://start). While you talk with “Phone microphone” on, the Mac input changes to BlackHole. After that, your usual microphone comes back.")
        }
    }

    @ViewBuilder private var macScreen: some View {
        Section {
            Toggle("Allow remote desktop", isOn: $server.remoteDesktop)
            if server.remoteDesktop && !server.screenAllowed {
                Label("Allow Screen Recording for Wingdee Helper in System Settings, then start the helper again.", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                Button("Open Screen Recording settings") { openScreenRecording() }
            }
        } footer: {
            Text("Your paired iPhone can see the screen of this Mac, at home and over Tailscale. Only a phone with the pairing key can connect.")
        }
        Section {
            Toggle("Dark displays in a session", isOn: $privacy)
            Toggle("Block this keyboard and trackpad in a session", isOn: $inputLock)
            Toggle("Lock the Mac when a session ends", isOn: $lockAtEnd)
        } header: {
            Text("Privacy at the Mac")
        } footer: {
            if inputLock { Text("At the Mac, hold Escape for 2 seconds to end a session and lock the Mac.") }
        }
        .disabled(!server.remoteDesktop)
        Section("Sound") {
            Toggle("Send the sound of this Mac to the iPhone", isOn: $screenSound)
        }
        .disabled(!server.remoteDesktop)
    }

    private func openScreenRecording() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") { NSWorkspace.shared.open(url) }
    }

    private func status(_ ok: Bool, yes: String, no: String) -> some View {
        Label(ok ? yes : no, systemImage: ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
            .foregroundStyle(ok ? .green : .orange)
    }

    private func browse() {
        let browser = NWBrowser(for: .bonjour(type: "_airplay._tcp", domain: nil), using: .tcp)
        browser.browseResultsChangedHandler = { results, _ in
            appleTVs = results.compactMap { if case let .service(name, _, _, _) = $0.endpoint { name } else { nil } }
        }
        browser.start(queue: .main)
        self.browser = browser
    }
}

private struct ModuleRow: View {
    @Binding var module: VoiceModule
    let delete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                TextField("Name", text: $module.name).labelsHidden().textFieldStyle(.roundedBorder).font(.headline).frame(width: 180)
                Spacer()
                Button(role: .destructive, action: delete) { Image(systemName: "trash") }
                    .buttonStyle(.borderless).help("Delete this module").accessibilityLabel("Delete \(module.name)")
            }
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                GridRow {
                    Text("Phone button").foregroundStyle(.secondary)
                    Picker("Phone button", selection: $module.hold) {
                        Text("Hold to talk").tag(true)
                        Text("Tap to start and stop").tag(false)
                    }
                    .pickerStyle(.segmented).labelsHidden().fixedSize()
                }
                GridRow {
                    Text("Phone microphone").foregroundStyle(.secondary)
                    Toggle("Send the phone microphone to the Mac", isOn: $module.usesMic).toggleStyle(.checkbox)
                }
                action("On start", $module.start)
                action("On stop", $module.stop)
                action("Cancel button", $module.cancel)
            }
        }
        .padding(.vertical, 4)
    }

    private func action(_ title: String, _ text: Binding<String>) -> some View {
        let invalid = ModuleAction(text.wrappedValue) == nil
        return GridRow {
            Text(title).foregroundStyle(.secondary)
            HStack(spacing: 6) {
                TextField(title, text: text, prompt: Text("No action"))
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.body, design: .monospaced))
                    .frame(maxWidth: 260)
                if invalid {
                    Label("Not a shortcut or URL", systemImage: "exclamationmark.triangle.fill")
                        .font(.callout).foregroundStyle(.orange)
                }
            }
        }
    }
}

struct PairingSheet: View {
    @EnvironmentObject var server: Server
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 16) {
            Text("Scan with Wingdee on your iPhone").font(.headline)
            if let image = qr(server.pairingLink.url.absoluteString) {
                Image(nsImage: image).interpolation(.none).resizable().frame(width: 240, height: 240)
                    .accessibilityLabel("Pairing QR code")
            }
            Text("Check code: \(server.pairingLink.fingerprint)").font(.system(.title3, design: .monospaced))
            Text("This code is the key to your Mac. Do not share it.").font(.caption).foregroundStyle(.secondary)
            HStack {
                Button("Copy link") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(server.pairingLink.url.absoluteString, forType: .string)
                }
                Button("New key (unpairs all phones)", role: .destructive) { server.resetKey() }
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
    }

    private func qr(_ text: String) -> NSImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)) else { return nil }
        let rep = NSCIImageRep(ciImage: output)
        let image = NSImage(size: rep.size)
        image.addRepresentation(rep)
        return image
    }
}
