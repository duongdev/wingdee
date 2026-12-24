import SwiftUI
import WingdeeKit

/// The buttons the user can put above the trackpad and above or below the scroll strip. The places are stored as lists of ids.
struct PadButton: Identifiable {
    let id: String
    let cap: String
    let name: String
    var code: UInt16 = 0
    var modifiers: Modifiers = []

    /// Not a key: the talk button. When it is in a place, it leaves the bottom row.
    static let talk = PadButton(id: "talk", cap: "Talk", name: "Talk button")
    // Not keys: actions of the app.
    static let stopVoice = PadButton(id: "stopVoice", cap: "Stop", name: "Stop the voice module (shown if the module has a stop action)")
    static let keyboard = PadButton(id: "keyboard", cap: "Keys", name: "Keyboard")
    static let rightClick = PadButton(id: "rightClick", cap: "Right", name: "Right click")

    static let all: [PadButton] = [
        talk, stopVoice, keyboard, rightClick,
        PadButton(id: "space", cap: "space", name: "Space", code: 49),
        PadButton(id: "delete", cap: "⌫", name: "Delete", code: 51),
        PadButton(id: "shiftReturn", cap: "⇧⏎", name: "Shift Return, new line", code: 36, modifiers: .shift),
        PadButton(id: "return", cap: "⏎", name: "Return", code: 36),
        PadButton(id: "esc", cap: "esc", name: "Escape", code: 53),
        PadButton(id: "tab", cap: "tab", name: "Tab", code: 48),
        PadButton(id: "up", cap: "↑", name: "Up", code: 126),
        PadButton(id: "down", cap: "↓", name: "Down", code: 125),
        PadButton(id: "left", cap: "←", name: "Left", code: 123),
        PadButton(id: "right", cap: "→", name: "Right", code: 124),
        PadButton(id: "copy", cap: "⌘C", name: "Copy", code: 8, modifiers: .command),
        PadButton(id: "paste", cap: "⌘V", name: "Paste", code: 9, modifiers: .command),
        PadButton(id: "undo", cap: "⌘Z", name: "Undo", code: 6, modifiers: .command),
        PadButton(id: "selectAll", cap: "⌘A", name: "Select all", code: 0, modifiers: .command),
        PadButton(id: "switchApp", cap: "⌘⇥", name: "Next app", code: 48, modifiers: .command),
        PadButton(id: "closeWindow", cap: "⌘W", name: "Close window or tab", code: 13, modifiers: .command),
    ]

    static func list(_ stored: String) -> [PadButton] {
        stored.split(separator: ",").compactMap { id in all.first { $0.id == id } }
    }
}

/// The three places. The keys are the names in UserDefaults.
enum PadPlace: String, CaseIterable, Identifiable {
    case quick = "buttonsQuick", below = "buttonsBelow", stripTop = "buttonsStripTop", stripBottom = "buttonsStripBottom"

    var id: String { rawValue }
    var title: String {
        switch self {
        case .quick: "Above the trackpad"
        case .below: "Below the trackpad"
        case .stripTop: "Above the scroll strip"
        case .stripBottom: "Below the scroll strip"
        }
    }
    var standard: String {
        switch self {
        case .quick: "space,delete,shiftReturn,return"
        case .below: "stopVoice,keyboard,rightClick"
        default: ""
        }
    }
}

/// Settings page for one place: reorder, remove, add.
struct PadPlaceEditor: View {
    let place: PadPlace
    @AppStorage private var stored: String

    init(place: PadPlace) {
        self.place = place
        _stored = AppStorage(wrappedValue: place.standard, place.rawValue)
    }

    private var ids: [String] { PadButton.list(stored).map(\.id) }
    private func save(_ ids: [String]) { stored = ids.joined(separator: ",") }

    var body: some View {
        List {
            Section {
                ForEach(PadButton.list(stored)) { row($0) }
                    .onMove { from, to in var next = ids; next.move(fromOffsets: from, toOffset: to); save(next) }
                    .onDelete { at in var next = ids; next.remove(atOffsets: at); save(next) }
                if ids.isEmpty { Text("No buttons here").foregroundStyle(.secondary) }
            } header: {
                Text("Shown, in this order")
            } footer: {
                Text(place == .quick || place == .below ? "From left to right. The last one is nearest the right thumb. Four or five fit well on a folded phone." : "From top to bottom. Each button makes the scroll strip shorter.")
            }
            Section("Add") {
                ForEach(PadButton.all.filter { !ids.contains($0.id) }) { button in
                    Button { save(ids + [button.id]) } label: {
                        HStack { row(button); Spacer(); Image(systemName: "plus.circle.fill").foregroundStyle(.green) }
                    }
                    .foregroundStyle(.primary)
                    .accessibilityLabel("Add \(button.name)")
                }
            }
        }
        .environment(\.editMode, .constant(.active))
        .navigationTitle(place.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ button: PadButton) -> some View {
        HStack(spacing: 12) {
            Text(button.cap).font(.subheadline.weight(.semibold)).frame(width: 56, height: 32)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .accessibilityHidden(true)
            Text(button.name)
        }
    }
}
