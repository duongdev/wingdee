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
        VoiceModule(id: "spokenly", name: "Spokenly", start: "spokenly://start", stop: "spokenly://stop"),
    ]
}

enum ModuleRunner {
    static func run(_ text: String) {
        switch ModuleAction(text) {
        case .url(let url): NSWorkspace.shared.open(url)
        case .keys(let strokes):
            for (index, stroke) in strokes.enumerated() {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.08 * Double(index)) { Input.key(stroke) }
            }
        case .some(.none), nil: break
        }
    }
}
