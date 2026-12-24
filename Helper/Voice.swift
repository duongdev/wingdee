import AppKit
import WingdeeKit

/// A voice module is data, not code: what to press or open on start, stop and cancel.
struct VoiceModule: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var name = "New module"
    var start = ""
    var stop = ""
    var cancel = ""
    var hold = true
    var usesMic = true

    var info: VoiceModuleInfo {
        VoiceModuleInfo(id: id, name: name, hold: hold, usesMic: usesMic, canCancel: !cancel.trimmingCharacters(in: .whitespaces).isEmpty)
    }

    static let defaults = [
        // Stop is empty: release only closes the microphone, so Skydive finishes the request. Cancel stops Skydive.
        VoiceModule(id: "skydive", name: "Skydive", start: "ctrl+space", stop: "", cancel: "esc esc"),
        // The hands-free shortcut of Wispr Flow on a keyboard with no Fn key. One press starts, the next one stops.
        VoiceModule(id: "wisprflow", name: "Wispr Flow", start: "ctrl+opt+space", stop: "ctrl+opt+space", cancel: "esc"),
    ]
}

enum ModuleRunner {
    static func run(_ text: String) {
        switch ModuleAction(text) {
        case .url(let url):
            // The app that handles the URL must not come to the front: dictated text goes to the app the user is in.
            let front = NSWorkspace.shared.frontmostApplication
            let quiet = NSWorkspace.OpenConfiguration()
            quiet.activates = false
            NSWorkspace.shared.open(url, configuration: quiet) { _, _ in
                // Some apps come to the front by themselves. Give the focus back.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    if let front, NSWorkspace.shared.frontmostApplication != front { front.activate() }
                }
            }
        case .keys(let strokes):
            for (index, stroke) in strokes.enumerated() {
                // Timed like a finger: 40 ms down, 180 ms between keys. Apps that wait for a double tap (Skydive: esc esc) ignore keys with no time between them.
                let at = DispatchTime.now() + 0.18 * Double(index)
                DispatchQueue.main.asyncAfter(deadline: at) { Input.key(stroke, down: true) }
                DispatchQueue.main.asyncAfter(deadline: at + 0.04) { Input.key(stroke, down: false) }
            }
        case .some(.none), nil: break
        }
    }
}
