import SwiftUI
import WingdeeKit

/// The buttons the user can put above the trackpad and above or below the scroll strip. The places are stored as lists of ids.
struct PadButton: Identifiable {
    let id: String
    let cap: String
    let name: String
    var code: UInt16 = 0
    var modifiers: Modifiers = []
    /// Keyboard view only: a modifier that stays on for the next key.
    var latch: Modifiers?
    /// Not a key code: a media key or a system action on the Mac.
    var system: SystemKey?
    /// An SF Symbol in place of the cap text.
    var symbol: String?
    /// One press for each touch: a hold must not do it again and again.
    var once = false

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
        PadButton(id: "playPause", cap: "Play", name: "Play or pause", system: .playPause, symbol: "playpause.fill", once: true),
        PadButton(id: "previousTrack", cap: "Prev", name: "Previous track", system: .previous, symbol: "backward.fill", once: true),
        PadButton(id: "nextTrack", cap: "Next", name: "Next track", system: .next, symbol: "forward.fill", once: true),
        PadButton(id: "volumeDown", cap: "Vol−", name: "Volume down", system: .volumeDown, symbol: "speaker.wave.1.fill"),
        PadButton(id: "volumeUp", cap: "Vol+", name: "Volume up", system: .volumeUp, symbol: "speaker.wave.3.fill"),
        PadButton(id: "mute", cap: "Mute", name: "Mute", system: .mute, symbol: "speaker.slash.fill", once: true),
        PadButton(id: "brightnessDown", cap: "Dim", name: "Brightness down", system: .brightnessDown, symbol: "sun.min.fill"),
        PadButton(id: "brightnessUp", cap: "Bright", name: "Brightness up", system: .brightnessUp, symbol: "sun.max.fill"),
        PadButton(id: "sleepDisplay", cap: "Sleep", name: "Turn the display off", system: .sleepDisplay, symbol: "moon.fill", once: true),
        // The standard macOS shortcuts. They do nothing if the user changed them in System Settings.
        PadButton(id: "lockScreen", cap: "Lock", name: "Lock the Mac", code: 12, modifiers: [.control, .command], symbol: "lock.fill", once: true),
        PadButton(id: "missionControl", cap: "Windows", name: "Mission Control", code: 126, modifiers: .control, symbol: "rectangle.3.group", once: true),
        PadButton(id: "screenshot", cap: "Shot", name: "Screenshot of the screen", code: 20, modifiers: [.command, .shift], symbol: "camera.viewfinder", once: true),
        PadButton(id: "fullScreen", cap: "Full", name: "Full screen on or off", code: 3, modifiers: [.control, .command], symbol: "arrow.up.left.and.arrow.down.right", once: true),
    ]
}

extension PadButton {
    static let closeKeys = PadButton(id: "k:close", cap: "Close", name: "Close keyboard")
    /// The buttons of the keyboard view: the keys, with ids of their own so the remote can have the same key, plus what only this view has.
    static let keys: [PadButton] = all.filter { $0.code != 0 || $0.system != nil || $0.id == "selectAll" }.map {
        PadButton(id: "k:" + $0.id, cap: $0.cap, name: $0.name, code: $0.code, modifiers: $0.modifiers, system: $0.system, symbol: $0.symbol, once: $0.once)
    } + [
        PadButton(id: "k:cmd", cap: "⌘", name: "Command", latch: .command),
        PadButton(id: "k:ctrl", cap: "⌃", name: "Control", latch: .control),
        PadButton(id: "k:opt", cap: "⌥", name: "Option", latch: .option),
        PadButton(id: "k:shift", cap: "⇧", name: "Shift", latch: .shift),
        closeKeys,
    ]
}

extension PadButton {
    /// The buttons of the Mac screen view, with ids of their own so the remote can have the same button.
    static let session: [PadButton] = all.map {
        PadButton(id: "s:" + $0.id, cap: $0.cap, name: $0.name, code: $0.code, modifiers: $0.modifiers, system: $0.system, symbol: $0.symbol, once: $0.once)
    }
    /// The button of the remote that a button of the Mac screen view stands for.
    var remoteForm: PadButton { PadButton.all.first { "s:" + $0.id == id } ?? self }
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
                guard let button = place.catalogue.first(where: { $0.id == id }), seen.insert(id).inserted else { return nil }
                return PadEntry(button: button, wide: part.hasSuffix("+"), newLine: part.hasPrefix("/"))
            }
        }
    }

    subscript(place: PadPlace) -> [PadEntry] { places[place] ?? [] }
    func contains(_ id: String) -> Bool { places.values.contains { $0.contains { $0.id == id } } }
    func unused(in place: PadPlace) -> [PadButton] { place.catalogue.filter { button in !self[place].contains { $0.id == button.id } } }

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
        var moved = ids.compactMap { id in all.first { $0.id == id } ?? place.catalogue.first { $0.id == id }.map { PadEntry(button: $0) } }
        // The remote and the keyboard view have their own buttons: a drag from one to the other does nothing.
        guard !moved.isEmpty, moved.allSatisfy({ entry in place.catalogue.contains { $0.id == entry.id } }) else { return }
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

/// The places. The keys are the names in UserDefaults.
enum PadPlace: String, CaseIterable, Identifiable, Hashable {
    case quick = "buttonsQuick", below = "buttonsBelow", stripTop = "buttonsStripTop", stripBottom = "buttonsStripBottom", keys = "buttonsKeys", sessionTop = "buttonsSessionTop", session = "buttonsSession"

    var id: String { rawValue }
    var title: String {
        switch self {
        case .quick: "Above the trackpad"
        case .below: "Below the trackpad"
        case .stripTop: "Above the scroll strip"
        case .stripBottom: "Below the scroll strip"
        case .keys: "Keyboard view"
        case .sessionTop: "Mac screen view, top"
        case .session: "Mac screen view, bottom"
        }
    }
    var standard: String {
        switch self {
        case .quick: "space,delete,shiftReturn,return"
        case .below: "stopVoice,keyboard,rightClick"
        case .keys: "k:esc,k:tab,k:up,k:delete,k:return,/k:cmd,k:left,k:down,k:right,k:space,/k:ctrl,k:opt,k:shift,k:close"
        case .session: "s:keyboard,s:rightClick,s:talk"
        default: ""
        }
    }
    var catalogue: [PadButton] { self == .keys ? PadButton.keys : self == .session || self == .sessionTop ? PadButton.session : PadButton.all }
    var hasLines: Bool { self == .quick || self == .below || self == .keys }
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
                Text("The switch makes a button wide. " + (place.hasLines ? "From left to right. The last one is nearest the right thumb." : "From top to bottom. Each button makes the scroll strip shorter."))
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

/// The lines of a place: the real buttons in normal use, tiles that can be dragged in edit mode.
struct PadLines<Live: View>: View {
    @ObservedObject var layout: PadLayout
    let place: PadPlace
    let height: CGFloat
    let editing: Bool
    /// The buttons of a line that have something to show now. Not used in edit mode.
    var shown: ([PadEntry]) -> [PadEntry] = { $0 }
    @ViewBuilder let live: (PadEntry) -> Live

    var body: some View {
        let lines = layout.lines(place)
        VStack(spacing: 8) {
            ForEach(Array(lines.indices), id: \.self) { line in
                let shown = editing ? lines[line] : shown(lines[line])
                if !shown.isEmpty {
                    HStack(alignment: .top, spacing: 8) {
                        // A line with too many buttons still goes to a second line: a button is not made too small.
                        WeightedRow(weights: shown.map { $0.wide ? 2 : 1 }) {
                            if editing {
                                ForEach(shown) { PadEditTile(entry: $0, layout: layout).frame(height: height) }
                                    .reorderable(collectionID: PadSpot(place: place, line: line))
                            } else {
                                ForEach(shown) { live($0).frame(height: height) }
                            }
                        }
                        if editing { PadAddMenu(layout: layout, place: place, line: line, buttons: layout.unused(in: place)).frame(width: 44, height: height) }
                    }
                }
            }
            // Any button, also one of this place: this is how a button gets a line of its own.
            if editing { PadAddMenu(layout: layout, place: place, line: lines.count, buttons: place.catalogue, title: "New line").frame(height: 32) }
        }
        .buttonStyle(.plain)
    }
}

/// The look of a button on the remote.
struct PadCap: View {
    let title: String
    var caption: String?
    var symbol: String?

    var body: some View {
        VStack(spacing: 2) {
            if let caption { Text(caption).font(.caption2.weight(.medium)).foregroundStyle(Theme.muted).lineLimit(1) }
            if let symbol { Image(systemName: symbol).font(.body.weight(.semibold)) } else { Text(title).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.6) }
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(Theme.text)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.line))
    }
}

/// A button in edit mode. Not the real button: a tap here changes the size, and it must not press a key on the Mac.
struct PadEditTile: View {
    let entry: PadEntry
    let layout: PadLayout
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        PadCap(title: entry.button.cap, symbol: entry.button.symbol)
            // Room for the remove badge inside the tile: a drag lifts only what is inside, and cut a badge that hung out.
            .padding([.top, .leading], 8)
            .overlay(alignment: .topLeading) {
                Button { layout.remove(entry.id); Haptic.tick() } label: {
                    Image(systemName: "minus.circle.fill").font(.title3).symbolRenderingMode(.palette).foregroundStyle(.white, .red)
                        .frame(width: 32, height: 32)
                }
                .offset(x: -5, y: -5)
                .accessibilityLabel("Remove \(entry.button.name)")
            }
            .onTapGesture { layout.toggleWide(entry.id); Haptic.tick() }
            .modifier(Wiggle(on: !reduceMotion))
            .accessibilityLabel(entry.button.name)
            .accessibilityHint("Tap to make it \(entry.wide ? "normal" : "wide")")
    }
}

/// The dashed "+" of edit mode: a menu of the buttons to put in a place.
struct PadAddMenu: View {
    let layout: PadLayout
    let place: PadPlace
    var line: Int?
    let buttons: [PadButton]
    var title: String?

    var body: some View {
        Menu {
            ForEach(buttons) { button in
                Button("\(button.cap)  \(button.name)") { layout.move([button.id], to: place, line: line); Haptic.tick() }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "plus").font(.subheadline.weight(.bold))
                if let title { Text(title).font(.caption.weight(.semibold)) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(Theme.ok)
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.ok, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])))
        }
        .accessibilityLabel(title.map { "\($0), \(place.title)" } ?? "Add a button, \(place.title)")
    }
}

/// The small rocking of home screen icons in edit mode.
struct Wiggle: ViewModifier {
    let on: Bool
    @State private var tilted = false

    func body(content: Content) -> some View {
        content
            .rotationEffect(.degrees(on ? (tilted ? 1.2 : -1.2) : 0))
            .animation(on ? .easeInOut(duration: 0.14).repeatForever(autoreverses: true) : nil, value: tilted)
            .onAppear { tilted = true }
    }
}
