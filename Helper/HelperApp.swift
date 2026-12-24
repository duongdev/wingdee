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
        #endif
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
