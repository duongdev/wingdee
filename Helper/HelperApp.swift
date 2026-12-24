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
        Window("Wingdee Helper", id: "settings") {
            SettingsView().environmentObject(server)
        }
        .windowResizability(.contentSize)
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
        Button("Quit Wingdee Helper") { NSApp.terminate(nil) }
    }
}
