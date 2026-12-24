import SwiftUI

/// A large button that is active while pressed. The button stays in place; only its color and text change.
/// VoiceOver and keyboard users get a toggle, because they cannot hold.
struct HoldButton: View {
    let title: String
    let subtitle: String
    let activeTitle: String
    let activeSubtitle: String
    let tint: Color
    let onTint: Color
    let isOn: Bool
    /// True when a press alone turns the button on and off (tap mode). Then release does nothing.
    let pressToggles: Bool
    /// Shown in the lower part of the button while it is on: the sound the microphone takes.
    var level: MicLevel?
    /// A symbol name. Then the button is small and shows only the symbol, for a narrow place.
    var icon: String?
    /// The thumb went up by `slideDistance` while it holds the button. Then the button shows a lock as the target of the slide.
    var slideUp: (() -> Void)?
    let press: () -> Void
    let release: () -> Void
    private let slideDistance: CGFloat = 44

    // Goes back to false when the touch ends and also when the system cancels it.
    @GestureState private var down = false
    /// How far up the thumb is now, and if this touch did its slide already.
    @GestureState private var lift: CGFloat = 0
    @State private var slid = false

    private func toggle() {
        if isOn && !pressToggles { release() } else { press() }
    }

    var body: some View {
        let corner: CGFloat = icon == nil ? 24 : 14
        VStack(spacing: 6) {
            if let icon {
                Image(systemName: icon).font(.title3.weight(.bold))
            } else {
                Text(isOn ? activeTitle : title).font(.headline.weight(.bold)).lineLimit(1).minimumScaleFactor(0.7)
                Text(isOn ? activeSubtitle : subtitle).font(.caption.weight(.medium)).lineLimit(1).minimumScaleFactor(0.7)
            }
        }
        .frame(maxWidth: .infinity, minHeight: icon == nil ? 108 : 44, maxHeight: icon == nil ? nil : .infinity)
        .foregroundStyle(isOn ? onTint : Theme.text)
        .background {
            ZStack {
                isOn ? tint : Theme.raised
                if isOn, let level { LevelWave(level: level).accessibilityHidden(true) }
            }
            .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        }
        .contentShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .overlay(alignment: .top) {
            if slideUp != nil, down, isOn, !slid {
                // It grows as the thumb comes near, so the person sees how far to go.
                Label("Slide up to lock", systemImage: "lock.fill").labelStyle(.iconOnly).font(.footnote.weight(.bold))
                    .foregroundStyle(onTint).padding(8).background(.white.opacity(0.35), in: Circle())
                    .scaleEffect(1 + min(1, lift / slideDistance) * 0.5)
                    .offset(y: -18)
                    .accessibilityHidden(true)
            }
        }
        .gesture(
            DragGesture(minimumDistance: 0)
                .updating($down) { _, down, _ in down = true }
                .updating($lift) { drag, lift, _ in lift = max(0, -drag.translation.height) }
        )
        // One press and one release for each touch, whatever the owner does to isOn in between.
        .onChange(of: down) { _, down in if down { press() } else { slid = false; release() } }
        .onChange(of: lift >= slideDistance) { _, far in
            if far, !slid, let slideUp { slid = true; slideUp() }
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: isOn)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { toggle() }
        .focusable()
        .onKeyPress(.space) { toggle(); return .handled }
    }
}
