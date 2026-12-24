import SwiftUI
import WingdeeKit

/// A text field whose changes go to the Mac as they happen, plus the keys a phone keyboard does not have.
struct KeyboardPanel: View {
    let remote: Remote
    /// Off where the panel is always on screen: the software keyboard must not cover the hold buttons.
    let autofocus: Bool
    /// Runs after the software keyboard is told to go away.
    var close: () -> Void = {}
    @State private var text = ""
    @State private var latched: Modifiers = []
    @State private var clearing = false
    /// The modifiers of the key that is held now: its repeats must use the same ones.
    @State private var heldModifiers: Modifiers = []
    @FocusState private var focused: Bool

    private static let keys: [(cap: String, name: String, code: UInt16?, modifier: Modifiers?)] = [
        ("esc", "Escape", 53, nil), ("tab", "Tab", 48, nil), ("↑", "Up", 126, nil), ("del", "Delete", 51, nil), ("⏎", "Return", 36, nil),
        ("⌘", "Command", nil, .command), ("←", "Left", 123, nil), ("↓", "Down", 125, nil), ("→", "Right", 124, nil), ("space", "Space", 49, nil),
        ("⌃", "Control", nil, .control), ("⌥", "Option", nil, .option), ("⇧", "Shift", nil, .shift),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Text goes to the Mac as you type", text: $text)
                .focused($focused)
                .submitLabel(.return)
                .padding(.horizontal, 16)
                .frame(height: 52)
                .background(Theme.ground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.line))
                .onChange(of: text) { old, new in typed(old, new) }
                .onSubmit {
                    press(36)
                    clearing = !text.isEmpty
                    text = ""
                    focused = true
                }
                .accessibilityLabel("Type on the Mac")
                .toolbar {
                    ToolbarItemGroup(placement: .keyboard) {
                        Spacer()
                        Button("Close keyboard") { focused = false; close() }
                    }
                }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
                ForEach(Self.keys, id: \.name) { key in
                    let on = key.modifier.map(latched.contains) ?? false
                    let cap = Text(key.cap).font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .foregroundStyle(on ? Theme.ground : Theme.text)
                        .background(on ? Theme.text : Theme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.line))
                    Group {
                        if let modifier = key.modifier {
                            Button { latched.formSymmetricDifference(modifier); Haptic.tick() } label: { cap }.buttonStyle(.plain)
                        } else if let code = key.code {
                            RepeatButton { isRepeat in
                                if !isRepeat { heldModifiers = latched; latched = [] }
                                remote.send(.key(code: code, modifiers: heldModifiers))
                            } label: { cap }
                        }
                    }
                    .accessibilityLabel(key.name)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
                Color.clear.accessibilityHidden(true)
                // Last column: next to the right thumb.
                Button { focused = false; close(); Haptic.tap() } label: {
                    Image(systemName: "keyboard.chevron.compact.down").font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .foregroundStyle(Theme.onPoint)
                        .background(Theme.point, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close keyboard")
            }
        }
        .onAppear { focused = autofocus }
    }

    private func press(_ code: UInt16) {
        remote.send(.key(code: code, modifiers: latched))
        latched = []
    }

    /// Sends the difference between the old and the new field text: backspaces, then the new end.
    private func typed(_ old: String, _ new: String) {
        // Return cleared the field: the text is already on the Mac, so do not delete it there.
        if clearing { clearing = false; return }
        guard old != new else { return }
        let (deletes, added) = typingDelta(old: old, new: new)
        // A latched modifier turns one typed letter into a shortcut, for example Command and C.
        if !latched.isEmpty, deletes == 0, added.count == 1, let code = Key.codes[added.lowercased()] {
            press(code)
            // The letter was not typed on the Mac, so it must not stay in the field.
            clearing = true
            text = old
            return
        }
        for _ in 0..<deletes { remote.send(.key(code: 51, modifiers: [])) }
        if !added.isEmpty { remote.send(.text(added)) }
    }
}
