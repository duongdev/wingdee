import SwiftUI

/// First-run guide: one row for each thing the Mac must allow, in the order to do them.
struct SetupGuide: View {
    @EnvironmentObject var server: Server
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismiss) private var dismiss
    @State private var showPairing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Set up Wingdee Helper").font(.title2.bold())
                Text("Do steps 1 to 3. Steps 4 to 6 are optional. This window updates as you go.")
                    .foregroundStyle(.secondary)
            }
            step(1, "Allow Accessibility", done: server.accessibility,
                 "Wingdee Helper needs this to move the cursor, click and type. In the list that opens, turn on Wingdee Helper.") {
                Button("Open Accessibility settings") {
                    server.requestAccessibility()
                    open("x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
                }
            }
            step(2, "Allow Local Network", done: server.phoneConnected ? true : nil,
                 "macOS asks one time if Wingdee Helper can find devices on your network. Select Allow. If you selected Don't Allow, turn it on in the settings.") {
                Button("Open Local Network settings") {
                    open("x-apple.systempreferences:com.apple.preference.security?Privacy_LocalNetwork")
                }
            }
            step(3, "Pair your iPhone", done: server.phoneConnected,
                 "Open Wingdee on the iPhone and scan the QR code. The iPhone and the Mac must be on the same Wi-Fi.") {
                Button("Show QR code") { showPairing = true }
            }
            step(4, "Optional: phone microphone for voice", done: server.blackHoleLoaded,
                 "To send your voice to apps such as Skydive, the Mac needs a virtual microphone (BlackHole 2ch, free). The button downloads it, asks for your Mac password, and installs it. Sound stops for a few seconds. Mouse and keyboard work without it.") {
                HStack {
                    Button(VoiceDriver.installed ? "Load voice driver" : "Install voice driver") { server.installVoiceDriver() }
                        .disabled(server.driverBusy)
                    if server.driverBusy { ProgressView().controlSize(.small) }
                }
                if let error = server.driverError { Text(error).font(.callout).foregroundStyle(.orange) }
            }
            step(5, "Optional: Cast to Apple TV", done: !server.castTarget.isEmpty,
                 "Select your Apple TV one time. Then the Cast button on the iPhone starts screen mirroring.") {
                Button("Open Settings") { openWindow(id: "settings") }
            }
            step(6, "Optional: remote desktop", done: server.remoteDesktop && server.screenAllowed,
                 "See the screen of this Mac on the iPhone. Turn on Allow remote desktop in Settings, then allow Screen Recording for Wingdee Helper.") {
                Button("Open Settings") { openWindow(id: "settings") }
            }
            HStack {
                Text("Find this guide again in the menu bar: Wingdee > Setup guide.").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 560)
        .fixedSize(horizontal: false, vertical: true)
        .sheet(isPresented: $showPairing) { PairingSheet().environmentObject(server) }
        .onAppear {
            UserDefaults.standard.set(true, forKey: "setupSeen")
            server.refreshStatus()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in server.refreshStatus() }
    }

    /// `done` nil means the Mac cannot tell: the row then shows only its number.
    private func step(_ number: Int, _ title: String, done: Bool?, _ text: String, @ViewBuilder action: () -> some View) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: done == true ? "checkmark.circle.fill" : "\(number).circle")
                .font(.title2)
                .foregroundStyle(done == true ? Color.green : Color.secondary)
                .accessibilityLabel(done == true ? "Step \(number), done" : "Step \(number), not done")
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.headline)
                Text(text).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if done != true { action() }
            }
        }
    }

    private func open(_ url: String) {
        NSWorkspace.shared.open(URL(string: url)!)
    }
}
