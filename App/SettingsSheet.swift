import SwiftUI
import WingdeeKit

struct SettingsSheet: View {
    @EnvironmentObject var remote: Remote
    /// Closes Settings and starts edit mode on the remote.
    var editButtons: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @AppStorage("trackpadSpeed") private var trackpadSpeed = 1.6
    @AppStorage("screen") private var screenOn = false
    @AppStorage("screenScale") private var screenScale = 1.5
    @AppStorage("screenSound") private var screenSound = true
    @AppStorage("screenFast") private var screenFast = false
    @State private var password = ""
    @State private var passwordSaved = MacPassword.saved
    @State private var passwordFailed = false
    @AppStorage("pointerSpeed") private var pointerSpeed = 2000.0
    @AppStorage("invertPointerX") private var invertX = false
    @AppStorage("invertPointerY") private var invertY = false
    @AppStorage("pointerSteady") private var steady = 0.6
    @AppStorage("scrollMomentum") private var momentum = true
    @AppStorage("reach") private var reach = 0.74
    @AppStorage("dictationLanguage") private var language = ""
    @AppStorage("keepAwake") private var keepAwake = true
    @AppStorage("voice") private var voice = true
    @AppStorage("keysLow") private var keysLow = false
    @AppStorage("pushToSend") private var pushToSend = false
    @AppStorage("pushSensitivity") private var pushSensitivity = 0.5
    @AppStorage("pushWindow") private var pushWindow = 0.0

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NavigationLink("Features") { FeaturesView() }
                } footer: {
                    Text("Turn on only what you use. A feature that is off is not on the remote.")
                }
                if screenOn {
                    Section {
                        Picker("Size of the Mac screen", selection: $screenScale) {
                            Text("Larger text").tag(1.0)
                            Text("Default").tag(1.5)
                            Text("More space").tag(2.0)
                            Text("The Mac display as it is").tag(0.0)
                        }
                        Toggle("Play the Mac sound on this iPhone", isOn: $screenSound)
                        Toggle("Up to 120 frames each second", isOn: $screenFast)
                    } header: {
                        Text("Mac screen")
                    } footer: {
                        Text("For the first three, the Mac makes a screen with the shape of this iPhone, so the picture has no bars. Your displays show the same picture for the session. Default is the sharpest. With the sound on, the Mac speakers are silent in a session.")
                    }
                    Section {
                        if passwordSaved {
                            LabeledContent("Mac password", value: "Saved")
                            Button("Remove the password", role: .destructive) { MacPassword.remove(); passwordSaved = false }
                        } else {
                            SecureField("Mac login password", text: $password).textContentType(.password).autocorrectionDisabled().textInputAutocapitalization(.never)
                            Button("Save behind Face ID") {
                                passwordSaved = MacPassword.save(password)
                                passwordFailed = !passwordSaved
                                password = ""
                            }
                            .disabled(password.isEmpty)
                            if passwordFailed { Text("The iPhone did not save it. Face ID and a passcode must be on.").font(.footnote).foregroundStyle(.red) }
                        }
                    } header: {
                        Text("Unlock the Mac")
                    } footer: {
                        Text("The Mac locks when a session ends. With the password saved, a session unlocks the Mac after Face ID, with one try. The password stays in the Keychain of this iPhone only. It is lost when you set up Face ID again.")
                    }
                }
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
                if pushToSend && voice {
                    Section {
                        NavigationLink("Teach the gesture") { GestureTeachView() }
                        LabeledContent("Sensitivity") { Slider(value: $pushSensitivity, in: 0...1) }
                        Picker("Works after a talk for", selection: $pushWindow) {
                            Text("3 seconds").tag(3.0)
                            Text("10 seconds").tag(10.0)
                            Text("30 seconds").tag(30.0)
                            Text("No limit").tag(0.0)
                        }
                    } header: {
                        Text("Push to send")
                    } footer: {
                        Text("With no limit, you can read the text first; the gesture works until the next talk. Teach the gesture so the app knows how you do it.")
                    }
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
