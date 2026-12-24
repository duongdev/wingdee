import SwiftUI
import WingdeeKit

@main
struct WingdeeApp: App {
    @StateObject private var remote = Remote()
    @Environment(\.scenePhase) private var phase
    @State private var pending: PairingLink?

    var body: some Scene {
        WindowGroup {
            Group {
                if remote.link == nil { PairView() } else { RemoteView() }
            }
            .environmentObject(remote)
            .preferredColorScheme(.dark)
            // Any app or web page can open this link, so the user must confirm it.
            .onOpenURL { url in pending = PairingLink(url.absoluteString) }
            .alert("Pair with \(pending?.name ?? "this Mac")?", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } })) {
                Button("Pair") { if let pending { remote.pair(pending) } }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(remote.link == nil ? "Only pair with a link from your own Mac." : "This replaces your current Mac. Only pair with a link from your own Mac.")
            }
            .onChange(of: phase, initial: true) { _, phase in
                if phase == .active { remote.resume() } else if phase == .background { remote.suspend() }
            }
        }
    }
}
