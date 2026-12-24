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
        // Command with the "=" key: most apps take it as Command-Plus.
        PadButton(id: "zoomIn", cap: "⌘+", name: "Zoom in", code: 24, modifiers: .command),
        PadButton(id: "zoomOut", cap: "⌘−", name: "Zoom out", code: 27, modifiers: .command),
    ]
}

/// A button in a place. Wide: two units in a row, taller next to the scroll strip.
struct PadEntry: Identifiable {
    let button: PadButton
    var wide = false
    /// It starts a new line in the rows above and below the trackpad. The user sets the lines by drag.
    var newLine = false
    var id: String { button.id }
}

/// Where a drag can drop: a line of a place. The places next to the scroll strip have one line.
struct PadSpot: Hashable {
    let place: PadPlace
    var line = 0
}

/// Which buttons are in which place. One button is in one place at most, so a drag knows what it moves.
final class PadLayout: ObservableObject {
    @Published private var places: [PadPlace: [PadEntry]] = [:]

    init() {
        var seen = Set<String>()
        for place in PadPlace.allCases {
            let stored = UserDefaults.standard.string(forKey: place.rawValue) ?? place.standard
            // "space+" is the wide form of "space". "/space" starts a new line.
            places[place] = stored.split(separator: ",").compactMap { part in
                let id = String(part.drop { $0 == "/" }.prefix { $0 != "+" })
                guard let button = PadButton.all.first(where: { $0.id == id }), seen.insert(id).inserted else { return nil }
                return PadEntry(button: button, wide: part.hasSuffix("+"), newLine: part.hasPrefix("/"))
            }
        }
    }

    subscript(place: PadPlace) -> [PadEntry] { places[place] ?? [] }
    func contains(_ id: String) -> Bool { places.values.contains { $0.contains { $0.id == id } } }
    func unused(in place: PadPlace) -> [PadButton] { PadButton.all.filter { button in !self[place].contains { $0.id == button.id } } }

    /// The lines of a place, as the user set them.
    func lines(_ place: PadPlace) -> [[PadEntry]] {
        self[place].reduce(into: []) { lines, entry in
            if entry.newLine || lines.isEmpty { lines.append([entry]) } else { lines[lines.count - 1].append(entry) }
        }
    }

    /// Puts the buttons in `place`: before the button `before`, or at the end of `line` (a line that does not exist yet is made),
    /// or at the end of the place. They leave the place they were in.
    func move(_ ids: [String], to place: PadPlace, line: Int? = nil, before: String? = nil) {
        // A drop on itself changes nothing.
        guard before.map({ !ids.contains($0) }) ?? true else { return }
        // Found before the buttons leave: the line numbers change when a line gets empty.
        var after: String?
        var fresh = false
        if before == nil, let line {
            let lines = lines(place)
            fresh = line >= lines.count
            after = fresh ? nil : lines[line].last { !ids.contains($0.id) }?.id
            // The end of a line that has only these buttons: they are there already.
            if !fresh, after == nil { return }
        }
        let all = places.values.flatMap { $0 }
        var moved = ids.compactMap { id in all.first { $0.id == id } ?? PadButton.all.first { $0.id == id }.map { PadEntry(button: $0) } }
        guard !moved.isEmpty else { return }
        for index in moved.indices { moved[index].newLine = false }
        for key in PadPlace.allCases {
            // When the first button of a line leaves, the next one starts the line.
            var starts = false
            places[key] = self[key].compactMap { entry in
                if ids.contains(entry.id) { starts = starts || entry.newLine; return nil }
                var entry = entry
                if starts { entry.newLine = true; starts = false }
                return entry
            }
        }
        var list = self[place]
        if let index = list.firstIndex(where: { $0.id == before }) {
            // Before the first button of a line: the moved one starts that line now.
            moved[0].newLine = list[index].newLine
            list[index].newLine = false
            list.insert(contentsOf: moved, at: index)
        } else if let index = list.firstIndex(where: { $0.id == after }) {
            list.insert(contentsOf: moved, at: index + 1)
        } else {
            moved[0].newLine = fresh
            list.append(contentsOf: moved)
        }
        places[place] = list
        save()
    }

    func move(in place: PadPlace, from: IndexSet, to: Int) { places[place]?.move(fromOffsets: from, toOffset: to); save() }
    func remove(_ id: String) { for key in PadPlace.allCases { places[key]?.removeAll { $0.id == id } }; save() }

    func toggleWide(_ id: String) {
        for key in PadPlace.allCases {
            if let index = places[key]?.firstIndex(where: { $0.id == id }) { places[key]?[index].wide.toggle() }
        }
        save()
    }

    private func save() {
        for place in PadPlace.allCases {
            UserDefaults.standard.set(self[place].map { ($0.newLine ? "/" : "") + $0.id + ($0.wide ? "+" : "") }.joined(separator: ","), forKey: place.rawValue)
        }
    }
}

/// The three places. The keys are the names in UserDefaults.
enum PadPlace: String, CaseIterable, Identifiable, Hashable {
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

/// Settings page for one place: reorder, remove, add. The same as edit mode on the remote, as lists.
struct PadPlaceEditor: View {
    let place: PadPlace
    @EnvironmentObject var layout: PadLayout

    var body: some View {
        List {
            Section {
                ForEach(layout[place]) { entry in
                    HStack {
                        row(entry.button)
                        Spacer()
                        Toggle("Wide", isOn: Binding(get: { entry.wide }, set: { _ in layout.toggleWide(entry.id) })).labelsHidden()
                            .accessibilityLabel("\(entry.button.name), wide")
                    }
                }
                .onMove { from, to in layout.move(in: place, from: from, to: to) }
                .onDelete { at in at.map { layout[place][$0].id }.forEach(layout.remove) }
                if layout[place].isEmpty { Text("No buttons here").foregroundStyle(.secondary) }
            } header: {
                Text("Shown, in this order")
            } footer: {
                Text("The switch makes a button wide. " + (place == .quick || place == .below ? "From left to right. The last one is nearest the right thumb." : "From top to bottom. Each button makes the scroll strip shorter."))
            }
            Section {
                ForEach(layout.unused(in: place)) { button in
                    Button { layout.move([button.id], to: place) } label: {
                        HStack { row(button); Spacer(); Image(systemName: "plus.circle.fill").foregroundStyle(.green) }
                    }
                    .foregroundStyle(.primary)
                    .accessibilityLabel("Add \(button.name)")
                }
            } header: {
                Text("Add")
            } footer: {
                Text("A button is in one place only. If you add one that is in another place, it moves here.")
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

/// A row that gives each button its share of the width: one unit, or two for a wide button.
struct WeightedRow: Layout {
    /// Units for each button, in order. Passed in: a value set on a button does not come through a reorderable list.
    var weights: [CGFloat]
    var spacing: CGFloat = 8
    /// A unit is not made narrower than a touch target: the buttons that do not fit go to a new line.
    var minUnit: CGFloat = 44

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 0
        let lines = CGFloat(lines(subviews.count, width: width).count)
        return CGSize(width: width, height: lines * lineHeight(subviews) + max(0, lines - 1) * spacing)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let height = lineHeight(subviews)
        var y = bounds.minY
        for line in lines(subviews.count, width: bounds.width) {
            // Each line fills the width.
            let unit = (bounds.width - spacing * CGFloat(line.count - 1)) / line.map(units).reduce(0, +)
            var x = bounds.minX
            for index in line {
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(width: unit * units(index), height: height))
                x += unit * units(index) + spacing
            }
            y += height + spacing
        }
    }

    private func units(_ index: Int) -> CGFloat { index < weights.count ? weights[index] : 1 }

    private func lineHeight(_ subviews: Subviews) -> CGFloat {
        subviews.map { $0.sizeThatFits(.unspecified).height }.max() ?? 0
    }

    /// The indexes of the buttons on each line.
    private func lines(_ count: Int, width: CGFloat) -> [[Int]] {
        var lines: [[Int]] = [], line: [Int] = [], used: CGFloat = 0
        for index in 0..<count {
            let need = units(index) * minUnit + (line.isEmpty ? 0 : spacing)
            if !line.isEmpty, used + need > width {
                lines.append(line)
                line = []
                used = 0
            }
            used += units(index) * minUnit + (line.isEmpty ? 0 : spacing)
            line.append(index)
        }
        return line.isEmpty ? lines : lines + [line]
    }
}

/// Drag to reorder is on only in edit mode. In normal use a long press on a key must repeat the key, not lift it.
struct PadReorder: ViewModifier {
    let editing: Bool
    let layout: PadLayout

    func body(content: Content) -> some View {
        if editing {
            content.reorderContainer(for: PadEntry.self, in: PadSpot.self) { difference in
                var before: String?
                if case .before(let id) = difference.destination.position { before = id }
                let spot = difference.destination.collectionID
                layout.move(difference.sources, to: spot.place, line: spot.line, before: before)
            }
        } else {
            content
        }
    }
}
