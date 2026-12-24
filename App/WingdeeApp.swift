import SwiftUI
import WingdeeKit

@main
struct WingdeeApp: App {
    @StateObject private var remote = Remote()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            Group {
                if remote.link == nil { PairView() } else { RemoteView() }
            }
            .environmentObject(remote)
            .preferredColorScheme(.dark)
            .onOpenURL { url in
                if let link = PairingLink(url.absoluteString) { remote.pair(link) }
            }
            .onChange(of: phase, initial: true) { _, phase in
                if phase == .active { remote.resume() } else if phase == .background { remote.suspend() }
            }
        }
    }
}
