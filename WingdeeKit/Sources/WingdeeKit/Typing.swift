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

/// The same for dictation, where `new` is all the recognizer heard up to now. It revises its last words, and Delete corrects them on the Mac.
/// But after a pause a recognizer starts over with only the new words. Then the old text must stay: the new words go after it.
public func dictationDelta(old: String, new: String) -> (deletes: Int, insert: String) {
    let delta = typingDelta(old: old, new: new)
    // A revision keeps most of the old text. If less than half stays, this is a new start and not a revision.
    // 8: a first word or two can change fully.
    if old.count >= 8, !new.isEmpty, (old.count - delta.deletes) * 2 < old.count {
        return (0, " " + new.precomposedStringWithCanonicalMapping)
    }
    return delta
}
