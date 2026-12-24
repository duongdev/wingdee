import SwiftUI

/// A tall strip for the right thumb: move up or down on it to scroll the Mac.
struct ScrollStrip: View {
    let remote: Remote
    @State private var last: CGFloat = 0
    @State private var sinceTick: CGFloat = 0
    @State private var active = false

    var body: some View {
        VStack {
            Image(systemName: "chevron.up")
            Spacer()
            VStack(spacing: 5) {
                ForEach(0..<3, id: \.self) { _ in Capsule().frame(width: 18, height: 3) }
            }
            Spacer()
            Image(systemName: "chevron.down")
        }
        .font(.footnote.weight(.bold))
        .foregroundStyle(active ? Theme.point : Theme.muted)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(active ? Theme.point : Theme.line))
        .contentShape(Rectangle())
        // A touch stops the glide at once, also when the finger does not move.
        .simultaneousGesture(LongPressGesture(minimumDuration: 0).onEnded { _ in remote.stopGlide() })
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    if !active { remote.stopGlide() }
                    let delta = value.translation.height - last
                    last = value.translation.height
                    active = true
                    // 3 is the scroll gain, set by feel.
                    remote.scroll(dx: 0, dy: delta * 3)
                    sinceTick += abs(delta)
                    if sinceTick > 22 { sinceTick = 0; Haptic.tick() }
                }
                .onEnded { value in
                    last = 0; active = false
                    remote.glide(dx: 0, dy: value.velocity.height * 3)
                }
        )
        .accessibilityElement()
        .accessibilityLabel("Scroll")
        .accessibilityHint("Move up or down to scroll the Mac")
        .accessibilityAdjustableAction { direction in
            remote.scroll(dx: 0, dy: direction == .increment ? -160 : 160)
        }
    }
}
