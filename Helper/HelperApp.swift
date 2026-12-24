import SwiftUI

@main
struct HelperApp: App {
    @StateObject private var server = Server()

    init() {
        #if DEBUG
        // For test scripts: prints the pairing link, then exits. Not in release builds: the link is the key.
        if CommandLine.arguments.contains("--print-link") {
            print(Server.storedLink()?.url.absoluteString ?? "")
            exit(0)
        }
        // For test scripts: starts and stops the phone microphone path many times, as quick talks do, and counts the failures.
        if CommandLine.arguments.contains("--mic-selftest") {
            let mic = PhoneMic()
            var failed = 0
            for _ in 1...20 {
                if !mic.start() { failed += 1 }
                // A 440 Hz tone, so a recorder on BlackHole can prove that the sound arrives there.
                for part in 0..<10 {
                    var tone = Data()
                    for n in 0..<640 {
                        let sample = Int16(8000 * sin(2 * Double.pi * 440 * Double(part * 640 + n) / 16000))
                        withUnsafeBytes(of: sample.littleEndian) { tone.append(contentsOf: $0) }
                    }
                    mic.play(tone)
                }
                RunLoop.main.run(until: Date().addingTimeInterval(0.4))
                mic.stop()
                RunLoop.main.run(until: Date().addingTimeInterval(0.5))
            }
            print("mic selftest: \(failed) of 20 starts failed")
            exit(failed == 0 ? 0 : 1)
        }
        #endif
        // A session that did not end (a crash, a kill) left the displays dark.
        Brightness.restore()
    }

    var body: some Scene {
        MenuBarExtra("Wingdee", systemImage: server.phoneConnected ? "dot.radiowaves.left.and.right" : "antenna.radiowaves.left.and.right.slash") {
            MenuContent().environmentObject(server)
        }
        Window("Set up Wingdee Helper", id: "setup") {
            SetupGuide().environmentObject(server)
        }
        .windowResizability(.contentSize)
        .restorationBehavior(.disabled)
        // Shows by itself on the first start, and on each start until Accessibility is allowed.
        .defaultLaunchBehavior(server.accessibility && UserDefaults.standard.bool(forKey: "setupSeen") ? .suppressed : .presented)
        Window("Wingdee Helper", id: "settings") {
            SettingsView().environmentObject(server)
        }
        .windowResizability(.contentSize)
        .restorationBehavior(.disabled)
        .defaultLaunchBehavior(.suppressed)
    }
}

private struct MenuContent: View {
    @EnvironmentObject var server: Server
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Text(server.phoneConnected ? "Phone connected" : "No phone connected")
        Divider()
        Button("Settings…") {
            openWindow(id: "settings")
            NSApp.activate(ignoringOtherApps: true)
        }
        Button("Setup guide…") {
            openWindow(id: "setup")
            NSApp.activate(ignoringOtherApps: true)
        }
        Button("Quit Wingdee Helper") { NSApp.terminate(nil) }
    }
}
