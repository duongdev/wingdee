import SwiftUI
import WingdeeKit

/// A text field whose changes go to the Mac as they happen, plus the keys a phone keyboard does not have.
struct KeyboardPanel: View {
    let remote: Remote
    @ObservedObject var layout: PadLayout
    let editing: Bool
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
                .disabled(editing).opacity(editing ? 0.35 : 1)
                .toolbar {
                    ToolbarItemGroup(placement: .keyboard) {
                        Spacer()
                        Button("Close keyboard") { focused = false; close() }
                    }
                }
            PadLines(layout: layout, place: .keys, height: 46, editing: editing) { key($0.button) }
        }
        .onChange(of: editing) { _, editing in if editing { focused = false } }
        .onAppear { focused = autofocus && !editing }
    }

    @ViewBuilder private func key(_ button: PadButton) -> some View {
        if button.id == PadButton.closeKeys.id {
            // By default the last one: next to the right thumb.
            Button { focused = false; close(); Haptic.tap() } label: {
                Image(systemName: "keyboard.chevron.compact.down").font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .foregroundStyle(Theme.onPoint)
                    .background(Theme.point, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .accessibilityLabel("Close keyboard")
        } else if let modifier = button.latch {
            let on = latched.contains(modifier)
            Button { latched.formSymmetricDifference(modifier); Haptic.tick() } label: { cap(button.cap, on: on) }
                .accessibilityLabel(button.name)
                .accessibilityAddTraits(on ? .isSelected : [])
        } else {
            RepeatButton { isRepeat in
                if isRepeat, button.once { return }
                if !isRepeat { heldModifiers = latched; latched = [] }
                remote.send(button.system.map { .system($0) } ?? .key(code: button.code, modifiers: heldModifiers.union(button.modifiers)))
            } label: { cap(button.cap, on: false) }
            .accessibilityLabel(button.name)
        }
    }

    private func cap(_ title: String, on: Bool) -> some View {
        Text(title).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(on ? Theme.ground : Theme.text)
            .background(on ? Theme.text : Theme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.line))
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
