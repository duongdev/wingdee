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
    let press: () -> Void
    let release: () -> Void

    // Goes back to false when the touch ends and also when the system cancels it.
    @GestureState private var down = false

    private func toggle() {
        if isOn && !pressToggles { release() } else { press() }
    }

    var body: some View {
        VStack(spacing: 6) {
            Text(isOn ? activeTitle : title).font(.headline.weight(.bold)).lineLimit(1).minimumScaleFactor(0.7)
            Text(isOn ? activeSubtitle : subtitle).font(.caption.weight(.medium)).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, minHeight: 108)
        .foregroundStyle(isOn ? onTint : Theme.text)
        .background {
            ZStack {
                isOn ? tint : Theme.raised
                if isOn, let level { LevelWave(level: level).accessibilityHidden(true) }
            }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .gesture(DragGesture(minimumDistance: 0).updating($down) { _, down, _ in down = true })
        // One press and one release for each touch, whatever the owner does to isOn in between.
        .onChange(of: down) { _, down in if down { press() } else { release() } }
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
