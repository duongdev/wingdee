import Foundation

/// What to do on the Mac when the phone text field changes from `old` to `new`:
/// press Delete `deletes` times, then type `insert`.
public func typingDelta(old: String, new: String) -> (deletes: Int, insert: String) {
    let oldChars = Array(old), newChars = Array(new)
    var common = 0
    while common < oldChars.count, common < newChars.count, oldChars[common] == newChars[common] { common += 1 }
    // Precomposed form: one Vietnamese letter is one character on the Mac, so one Delete removes it.
    return (oldChars.count - common, String(newChars[common...]).precomposedStringWithCanonicalMapping)
}

/// Decides what dictation types. A recognizer changes its words while you talk, and after a pause it can start over with only the new words.
/// So text goes to the Mac only when a phrase is finished. Nothing on the Mac is deleted, and nothing is typed twice.
public struct DictationBuffer {
    /// The phrase the recognizer still works on. It is not on the Mac yet.
    public private(set) var pending = ""
    /// What the recognizer said at the last phrase end. A recognizer that never starts over repeats it at the start of each result.
    private var typed = ""

    public init() {}

    /// `heard` is all the recognizer reports now. `phraseEnd` is true when it says that this phrase will not change again.
    /// Returns the text to type on the Mac now, or an empty string.
    public mutating func hear(_ heard: String, phraseEnd: Bool) -> String {
        var text = heard
        if !typed.isEmpty {
            if heard.hasPrefix(typed) { text = String(heard.dropFirst(typed.count)) } else { typed = "" }
        }
        text = text.trimmingCharacters(in: .whitespaces)
        var out = ""
        // The recognizer started over but did not say that the old phrase was finished. Do not lose the old phrase.
        if !text.isEmpty, startsOver(from: pending, to: text) { out = pending + " " }
        if !text.isEmpty || phraseEnd { pending = text }
        if phraseEnd {
            if !pending.isEmpty { out += pending + " " }
            pending = ""
            typed = heard
        }
        return out.precomposedStringWithCanonicalMapping
    }

    /// The talk ended. Returns the phrase that was not finished.
    public mutating func flush() -> String {
        defer { pending = ""; typed = "" }
        return pending.isEmpty ? "" : (pending + " ").precomposedStringWithCanonicalMapping
    }

    /// A revision keeps most of the old text. If less than half stays, this is a new start. 8: a first word or two can change fully.
    /// A new start is also short. A text of the same length with another first word is a correction: typing the old one too would double it.
    private func startsOver(from old: String, to new: String) -> Bool {
        guard old.count >= 8, new.count * 2 < old.count else { return false }
        return zip(old, new).prefix { $0 == $1 }.count * 2 < old.count
    }
}
