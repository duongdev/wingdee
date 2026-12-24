import SwiftUI
import WingdeeKit

struct SettingsSheet: View {
    @EnvironmentObject var remote: Remote
    @Environment(\.dismiss) private var dismiss
    @AppStorage("trackpadSpeed") private var trackpadSpeed = 1.6
    @AppStorage("pointerSpeed") private var pointerSpeed = 2000.0
    @AppStorage("invertPointerX") private var invertX = false
    @AppStorage("invertPointerY") private var invertY = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Trackpad") {
                    LabeledContent("Speed") { Slider(value: $trackpadSpeed, in: 0.5...4) }
                }
                Section {
                    LabeledContent("Speed") { Slider(value: $pointerSpeed, in: 500...6000) }
                    Toggle("Invert left and right", isOn: $invertX)
                    Toggle("Invert up and down", isOn: $invertY)
                } header: {
                    Text("Pointer")
                } footer: {
                    Text("Hold “Hold to point” and turn your wrist. If the cursor goes the wrong way, set an invert switch.")
                }
                Section("Mac") {
                    LabeledContent("Paired with", value: remote.link?.name ?? "None")
                    Button("Forget this Mac", role: .destructive) { remote.forget(); dismiss() }
                }
                Section {
                    Button("Copy debug log") { UIPasteboard.general.string = Log.text }
                    Text(Log.text.split(separator: "\n").suffix(40).joined(separator: "\n"))
                        .font(.caption2.monospaced())
                        .textSelection(.enabled)
                } header: {
                    Text("Debug log")
                } footer: {
                    Text("Connection events since the app started. No key and no typed text.")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
