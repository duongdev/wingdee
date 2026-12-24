import SwiftUI
import WidgetKit

struct WingdeeControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "dev.duong.wingdee.open") {
            ControlWidgetButton(action: OpenWingdeeIntent()) {
                Label("Wingdee", systemImage: "appletvremote.gen4")
            }
        }
        .displayName("Wingdee")
        .description("Open the remote for your Mac.")
    }
}

@main
struct WingdeeControls: WidgetBundle {
    var body: some Widget { WingdeeControl() }
}
