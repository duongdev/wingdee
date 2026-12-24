import CoreImage.CIFilterBuiltins
import Network
import SwiftUI
import WingdeeKit

struct SettingsView: View {
    @EnvironmentObject var server: Server
    @State private var showPairing = false
    @State private var appleTVs: [String] = []
    @State private var browser: NWBrowser?

    var body: some View {
        Form {
            Section {
                LabeledContent("Phone") { status(server.phoneConnected, yes: "Connected", no: "Not connected") }
                LabeledContent("Accessibility") {
                    HStack {
                        status(server.accessibility, yes: "Allowed", no: "Not allowed")
                        if !server.accessibility { Button("Allow…") { server.requestAccessibility() } }
                    }
                }
                LabeledContent("BlackHole microphone") {
                    status(server.blackHoleLoaded, yes: "Ready", no: "Not loaded. Install BlackHole 2ch, then restart the Mac.")
                }
                if server.keyNotSaved {
                    Label("The Keychain did not save the pairing key. After a restart of the helper, pair the phone again with a new key.", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
                Button("Pair a phone") { showPairing = true }
            }
            Section {
                ForEach($server.modules) { $module in
                    ModuleRow(module: $module) { server.modules.removeAll { $0.id == module.id } }
                }
                Button("Add module") { server.modules.append(VoiceModule()) }
            } header: {
                Text("Voice modules")
            } footer: {
                Text("An action is a shortcut (ctrl+space), a sequence (esc esc) or a URL (spokenly://start). While you talk, the Mac input changes to BlackHole. After that, your usual microphone comes back.")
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
        }
        .formStyle(.grouped)
        .frame(width: 620)
        .fixedSize(horizontal: false, vertical: true)
        .sheet(isPresented: $showPairing) { PairingSheet().environmentObject(server) }
        .onAppear { server.refreshStatus(); browse() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in server.refreshStatus() }
        .onDisappear { browser?.cancel() }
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
        VStack(alignment: .leading) {
            HStack {
                TextField("Name", text: $module.name).labelsHidden().frame(width: 140)
                Toggle("Hold", isOn: $module.hold).help("On: hold the phone button to talk. Off: tap to start, tap to stop.")
                Toggle("Phone mic", isOn: $module.usesMic)
                Spacer()
                Button("Delete", role: .destructive, action: delete)
            }
            HStack {
                action("Start", $module.start)
                action("Stop", $module.stop)
                action("Cancel", $module.cancel)
            }
        }
    }

    private func action(_ title: String, _ text: Binding<String>) -> some View {
        let invalid = ModuleAction(text.wrappedValue) == nil
        return HStack(spacing: 4) {
            TextField(title, text: text, prompt: Text(title))
                .labelsHidden()
                .font(.system(.body, design: .monospaced))
            if invalid {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    .help("Not a valid shortcut or URL").accessibilityLabel("\(title): not a valid shortcut or URL")
            }
        }
    }
}

private struct PairingSheet: View {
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
