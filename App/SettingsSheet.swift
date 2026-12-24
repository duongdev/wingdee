import SwiftUI
import WingdeeKit

struct SettingsSheet: View {
    @EnvironmentObject var remote: Remote
    /// Closes Settings and starts edit mode on the remote.
    var editButtons: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @AppStorage("trackpadSpeed") private var trackpadSpeed = 1.6
    @AppStorage("pointerSpeed") private var pointerSpeed = 2000.0
    @AppStorage("invertPointerX") private var invertX = false
    @AppStorage("invertPointerY") private var invertY = false
    @AppStorage("pointerSteady") private var steady = 0.6
    @AppStorage("scrollMomentum") private var momentum = true
    @AppStorage("reach") private var reach = 0.74
    @AppStorage("dictationLanguage") private var language = ""
    @AppStorage("keepAwake") private var keepAwake = true
    @AppStorage("raiseToTalk") private var raiseToTalk = false
    @AppStorage("keysLow") private var keysLow = false
    @AppStorage("pushToSend") private var pushToSend = false
    @AppStorage("pushSensitivity") private var pushSensitivity = 0.5
    @AppStorage("pushWindow") private var pushWindow = 0.0

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Controls height") { Slider(value: $reach, in: 0.55...1) }
                } header: {
                    Text("Reach")
                } footer: {
                    Text("How far up the screen the trackpad and buttons go. Make it lower if your thumb cannot reach the top of the trackpad.")
                }
                Section {
                    Button("Edit buttons on the remote") { dismiss(); editButtons() }
                    ForEach(PadPlace.allCases) { place in
                        NavigationLink(place.title) { PadPlaceEditor(place: place) }
                    }
                } header: {
                    Text("Buttons")
                } footer: {
                    Text("On the remote, drag the buttons to move them. Or use these lists. You can also move the talk button to one of these places.")
                }
                Section {
                    Toggle("Keep screen on", isOn: $keepAwake)
                } footer: {
                    Text("The iPhone does not lock by itself while Wingdee is open.")
                }
                Section {
                    Toggle("Keyboard view at the bottom", isOn: $keysLow)
                } footer: {
                    Text("For the unfolded iPhone held sideways: the text field and the keys are low, in reach of the left thumb. They go up while the iPhone keyboard shows.")
                }
                Section {
                    Toggle("Raise to talk", isOn: $raiseToTalk)
                } footer: {
                    Text("Bring the top of the iPhone to your mouth to talk, and move it away to stop. The screen is off while it is near. It stops by itself after 10 seconds with no voice.")
                }
                Section {
                    Toggle("Push to send", isOn: $pushToSend)
                    if pushToSend {
                        NavigationLink("Teach the gesture") { GestureTeachView() }
                        LabeledContent("Sensitivity") { Slider(value: $pushSensitivity, in: 0...1) }
                        Picker("Works after a talk for", selection: $pushWindow) {
                            Text("3 seconds").tag(3.0)
                            Text("10 seconds").tag(10.0)
                            Text("30 seconds").tag(30.0)
                            Text("No limit").tag(0.0)
                        }
                    }
                } footer: {
                    Text("After a talk, push the iPhone away and stop it suddenly to press Return on the Mac. A countdown of 2 seconds covers the screen first: tap anywhere to cancel. With no limit, you can read the text first; the gesture works until the next talk. Teach the gesture so the app knows how you do it.")
                }
                Section("Trackpad and scroll") {
                    LabeledContent("Speed") { Slider(value: $trackpadSpeed, in: 0.5...4) }
                    Toggle("Smooth scroll with momentum", isOn: $momentum)
                }
                Section {
                    LabeledContent("Speed") { Slider(value: $pointerSpeed, in: 500...6000) }
                    LabeledContent("Stabilize") { Slider(value: $steady, in: 0...1) }
                    Toggle("Invert left and right", isOn: $invertX)
                    Toggle("Invert up and down", isOn: $invertY)
                } header: {
                    Text("Pointer")
                } footer: {
                    Text("Hold “Hold to point” and turn your wrist. If the cursor goes the wrong way, set an invert switch. Stabilize removes hand shake: more is steadier, but slow moves travel less.")
                }
                Section {
                    Picker("Language", selection: $language) {
                        Text("Same as iPhone").tag("")
                        ForEach(Dictation.languages, id: \.id) { Text($0.name).tag($0.id) }
                    }
                } header: {
                    Text("Dictation")
                } footer: {
                    Text("The “Dictation” voice module turns your speech into text on this iPhone and types it on the Mac. It needs no app and no driver on the Mac. If the iPhone cannot recognize the language by itself, it sends the audio to Apple.")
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
