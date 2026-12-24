import SwiftUI
import UIKit

/// One finger moves, tap clicks, two-finger tap is a right click, two fingers scroll, press-and-hold drags.
struct Trackpad: UIViewRepresentable {
    let remote: Remote
    @AppStorage("trackpadSpeed") private var speed = 1.6

    func makeCoordinator() -> Coordinator { Coordinator(remote) }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isMultipleTouchEnabled = true
        let c = context.coordinator
        let move = UIPanGestureRecognizer(target: c, action: #selector(Coordinator.move))
        move.maximumNumberOfTouches = 1
        let scroll = UIPanGestureRecognizer(target: c, action: #selector(Coordinator.scroll))
        scroll.minimumNumberOfTouches = 2
        scroll.maximumNumberOfTouches = 2
        let tap = UITapGestureRecognizer(target: c, action: #selector(Coordinator.tap))
        let rightTap = UITapGestureRecognizer(target: c, action: #selector(Coordinator.rightTap))
        rightTap.numberOfTouchesRequired = 2
        let drag = UILongPressGestureRecognizer(target: c, action: #selector(Coordinator.drag))
        drag.minimumPressDuration = 0.35
        // Fires the moment a finger lands, before any other gesture knows what it is: a touch stops the scroll glide.
        let touch = UILongPressGestureRecognizer(target: c, action: #selector(Coordinator.touchDown))
        touch.minimumPressDuration = 0
        touch.cancelsTouchesInView = false
        touch.delegate = c
        [move, scroll, tap, rightTap, drag, touch].forEach(view.addGestureRecognizer)
        return view
    }

    func updateUIView(_ view: UIView, context: Context) { context.coordinator.speed = speed }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

        @objc func touchDown(_ press: UILongPressGestureRecognizer) {
            if press.state == .began { remote.stopGlide() }
        }

        let remote: Remote
        var speed = 1.6
        private var last = CGPoint.zero
        private var scrolled: CGFloat = 0

        init(_ remote: Remote) { self.remote = remote }

        /// Fast motion travels further, slow motion stays exact.
        private func send(_ delta: CGPoint, velocity: CGPoint) {
            let gain = speed * (1 + min(hypot(velocity.x, velocity.y) / 1200, 2.5))
            remote.move(dx: delta.x * gain, dy: delta.y * gain)
        }

        @objc func move(_ pan: UIPanGestureRecognizer) {
            let t = pan.translation(in: pan.view)
            pan.setTranslation(.zero, in: pan.view)
            send(t, velocity: pan.velocity(in: pan.view))
        }

        @objc func scroll(_ pan: UIPanGestureRecognizer) {
            if pan.state == .began { remote.stopGlide() }
            if pan.state == .ended {
                let v = pan.velocity(in: pan.view)
                remote.glide(dx: v.x * 2, dy: v.y * 2)
                return
            }
            let t = pan.translation(in: pan.view)
            pan.setTranslation(.zero, in: pan.view)
            // 2 is the scroll gain, set by feel.
            remote.scroll(dx: t.x * 2, dy: t.y * 2)
            scrolled += abs(t.x) + abs(t.y)
            if scrolled > 22 { scrolled = 0; Haptic.tick() }
        }

        @objc func tap() { remote.stopGlide(); remote.click(.left); Haptic.tap() }
        @objc func rightTap() { remote.click(.right); Haptic.firm() }

        @objc func drag(_ press: UILongPressGestureRecognizer) {
            let point = press.location(in: press.view)
            switch press.state {
            case .began:
                last = point
                remote.send(.mouse(button: .left, down: true))
                Haptic.firm()
            case .changed:
                send(CGPoint(x: point.x - last.x, y: point.y - last.y), velocity: .zero)
                last = point
            case .ended, .cancelled, .failed:
                remote.send(.mouse(button: .left, down: false))
                Haptic.tap()
            default: break
            }
        }
    }
}
