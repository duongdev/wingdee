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
            // The remote is one fixed screen: larger sizes than this push the hold buttons off it.
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            // Any app or web page can open this link, so the user must confirm it.
            .onOpenURL { url in if pending == nil { pending = PairingLink(url.absoluteString) } }
            .alert("Pair with a Mac?", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } })) {
                Button("Pair") { if let pending { remote.pair(pending) } }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Check code: \(pending?.fingerprint ?? "")\nPair only if Wingdee Helper on your Mac shows the same code.\(remote.link == nil ? "" : " This replaces your current Mac.")\nName in the link (not verified): \(pending?.name ?? "")")
            }
            .onChange(of: phase, initial: true) { _, phase in
                if phase == .active { remote.resume() } else if phase == .background { remote.suspend() }
            }
        }
    }
}
