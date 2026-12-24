import SwiftUI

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
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
