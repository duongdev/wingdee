import SwiftUI
import UIKit

/// A tall strip for the right thumb: move up or down on it to scroll the Mac.
struct ScrollStrip: View {
    let remote: Remote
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
        .overlay(Touches(remote: remote, active: $active))
        .accessibilityElement()
        .accessibilityLabel("Scroll")
        .accessibilityHint("Move up or down to scroll the Mac")
        .accessibilityAdjustableAction { direction in
            remote.scroll(dx: 0, dy: direction == .increment ? -160 : 160)
        }
    }

    /// Raw touches, not a gesture: a gesture waits a moment before it reports a touch, and a touch must stop the glide at once.
    private struct Touches: UIViewRepresentable {
        let remote: Remote
        @Binding var active: Bool

        func makeUIView(context: Context) -> StripView {
            let view = StripView()
            view.remote = remote
            view.onActive = { active = $0 }
            return view
        }

        func updateUIView(_ view: StripView, context: Context) {}
    }

    final class StripView: UIView {
        var remote: Remote?
        var onActive: (Bool) -> Void = { _ in }
        // 3 is the scroll gain, set by feel.
        private let gain = 3.0
        private var lastY = 0.0
        private var lastTime = 0.0
        private var velocity = 0.0
        private var sinceTick = 0.0

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let touch = touches.first else { return }
            remote?.stopGlide()
            lastY = touch.location(in: self).y
            lastTime = touch.timestamp
            velocity = 0
            onActive(true)
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let touch = touches.first else { return }
            let y = touch.location(in: self).y, delta = y - lastY, dt = touch.timestamp - lastTime
            lastY = y; lastTime = touch.timestamp
            remote?.scroll(dx: 0, dy: delta * gain)
            // Mean of the last few samples, so one slow last sample does not remove the glide.
            if dt > 0 { velocity = velocity * 0.6 + (delta / dt) * 0.4 }
            sinceTick += abs(delta)
            if sinceTick > 22 { sinceTick = 0; Haptic.tick() }
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            onActive(false)
            // A thumb that stopped before it lifted means: no glide.
            let rested = (touches.first?.timestamp ?? 0) - lastTime > 0.1
            remote?.glide(dx: 0, dy: rested ? 0 : velocity * gain)
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { onActive(false) }
    }
}
