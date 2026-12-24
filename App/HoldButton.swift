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
    let press: () -> Void
    let release: () -> Void

    @State private var touching = false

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
        .background(isOn ? tint : Theme.raised, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in if !touching { touching = true; press() } }
                .onEnded { _ in touching = false; release() }
        )
        // SwiftUI does not report a cancelled touch. When the owner turns the button off, accept the next press.
        .onChange(of: isOn) { _, on in if !on { touching = false } }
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
