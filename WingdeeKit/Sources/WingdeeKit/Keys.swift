import Foundation

/// macOS virtual key codes.
// shortcut: ANSI (US) layout only; map through the current keyboard layout (UCKeyTranslate) if a shortcut letter lands wrong on another layout.
public enum Key {
    public static let codes: [String: UInt16] = {
        var map: [String: UInt16] = [
            "return": 36, "enter": 36, "tab": 48, "space": 49, "delete": 51, "backspace": 51,
            "esc": 53, "escape": 53, "left": 123, "right": 124, "down": 125, "up": 126,
            "f1": 122, "f2": 120, "f3": 99, "f4": 118, "f5": 96, "f6": 97, "f7": 98, "f8": 100,
            "f9": 101, "f10": 109, "f11": 103, "f12": 111,
        ]
        let letters: [(String, UInt16)] = [
            ("a", 0), ("s", 1), ("d", 2), ("f", 3), ("h", 4), ("g", 5), ("z", 6), ("x", 7), ("c", 8), ("v", 9),
            ("b", 11), ("q", 12), ("w", 13), ("e", 14), ("r", 15), ("y", 16), ("t", 17), ("1", 18), ("2", 19),
            ("3", 20), ("4", 21), ("6", 22), ("5", 23), ("9", 25), ("7", 26), ("8", 28), ("0", 29), ("o", 31),
            ("u", 32), ("i", 34), ("p", 35), ("l", 37), ("j", 38), ("k", 40), ("n", 45), ("m", 46),
        ]
        for (name, code) in letters { map[name] = code }
        return map
    }()

    static let modifiers: [String: Modifiers] = [
        "cmd": .command, "command": .command, "shift": .shift, "opt": .option, "option": .option,
        "alt": .option, "ctrl": .control, "control": .control,
    ]
}

public struct KeyStroke: Equatable {
    public var code: UInt16
    public var modifiers: Modifiers
    public init(code: UInt16, modifiers: Modifiers = []) { self.code = code; self.modifiers = modifiers }
}

public enum ModuleAction: Equatable {
    case none
    case url(URL)
    case keys([KeyStroke])

    /// "ctrl+space", "esc esc" (a sequence), "spokenly://start", or empty.
    public init?(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { self = .none; return }
        if trimmed.contains("://") {
            guard let url = URL(string: trimmed), url.scheme != nil else { return nil }
            self = .url(url); return
        }
        let text = trimmed.lowercased()
        var strokes: [KeyStroke] = []
        for chord in text.split(separator: " ") {
            var parts = chord.split(separator: "+").map(String.init)
            guard let keyName = parts.popLast(), let code = Key.codes[keyName] else { return nil }
            var mods: Modifiers = []
            for part in parts {
                guard let mod = Key.modifiers[part] else { return nil }
                mods.insert(mod)
            }
            strokes.append(KeyStroke(code: code, modifiers: mods))
        }
        self = .keys(strokes)
    }
}
