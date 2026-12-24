import SwiftUI

/// A large button that is active while pressed. The button stays in place; only its color and text change.
/// VoiceOver and keyboard users get a toggle, because they cannot hold.
struct HoldButton: View {
    let title: String
    let subtitle: String
    let activeTitle: String
    let tint: Color
    let onTint: Color
    let isOn: Bool
    let press: () -> Void
    let release: () -> Void

    @State private var touching = false

    var body: some View {
        VStack(spacing: 6) {
            Text(isOn ? activeTitle : title).font(.system(size: 17, weight: .bold))
            Text(isOn ? "Release to stop" : subtitle).font(.system(size: 12, weight: .medium)).lineLimit(1)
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
        .sensoryFeedback(.impact(weight: .medium), trigger: isOn)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { isOn ? release() : press() }
        .focusable()
        .onKeyPress(.space) { isOn ? release() : press(); return .handled }
    }
}
