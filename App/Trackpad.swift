import SwiftUI
import UIKit

/// One finger moves, tap clicks, two-finger tap is a right click, two fingers scroll, press-and-hold drags.
/// Optional: a pinch zooms, and three-finger swipes do what they do on a Mac trackpad.
struct Trackpad: UIViewRepresentable {
    let remote: Remote
    @AppStorage("trackpadSpeed") private var speed = 1.6
    @AppStorage("trackpadGestures") private var gestures = true

    func makeCoordinator() -> Coordinator { Coordinator(remote) }

    func makeUIView(context: Context) -> UIView {
        let view = PadView()
        view.isMultipleTouchEnabled = true
        // A touch stops the scroll glide at once.
        let c = context.coordinator
        view.onTouch = { [remote, weak c] first in remote.stopGlide(); if first { c?.touchLanded() } }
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
        let pinch = UIPinchGestureRecognizer(target: c, action: #selector(Coordinator.pinch))
        // A pinch and a scroll start the same way. Both run, and the coordinator decides which one the fingers do.
        pinch.delegate = c
        scroll.delegate = c
        c.pinchRecognizer = pinch
        c.scrollRecognizer = scroll
        c.optional = [pinch]
        // A pan and not swipe recognizers: a swipe recognizer loses to the move and scroll pans when one finger lands first.
        let swipe = UIPanGestureRecognizer(target: c, action: #selector(Coordinator.swipe))
        swipe.minimumNumberOfTouches = 3
        swipe.maximumNumberOfTouches = 3
        swipe.delegate = c
        c.swipeRecognizer = swipe
        c.optional.append(swipe)
        ([move, scroll, tap, rightTap, drag] + c.optional).forEach(view.addGestureRecognizer)
        return view
    }

    static func dismantleUIView(_ view: UIView, coordinator: Coordinator) { coordinator.release() }

    func updateUIView(_ view: UIView, context: Context) {
        context.coordinator.speed = speed
        context.coordinator.optional.forEach { $0.isEnabled = gestures }
    }

    /// Sees each finger land without a gesture recognizer, so it cannot disturb the other gestures.
    final class PadView: UIView {
        /// True for the first finger of a touch sequence.
        var onTouch: (Bool) -> Void = { _ in }
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            onTouch(event?.allTouches?.count == touches.count)
            super.touchesBegan(touches, with: event)
        }
        // Three-finger swipes are for the Mac here, not the undo and redo gestures of iOS.
        override var editingInteractionConfiguration: UIEditingInteractionConfiguration { .none }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        let remote: Remote
        var speed = 1.6
        /// The recognizers of the feature the user can turn off.
        var optional: [UIGestureRecognizer] = []
        weak var pinchRecognizer: UIPinchGestureRecognizer?
        weak var scrollRecognizer: UIPanGestureRecognizer?
        /// How far the scroll of this touch went. A scroll that just started can still become a pinch.
        private var scrollTravel: CGFloat = 0
        /// The Mac got the start of a zoom gesture and waits for its end.
        private var zooming = false
        private var lastTap = Date.distantPast
        /// The Mac got the start of a two-finger scroll and waits for its end.
        private var scrollOpen = false
        private var tapDrag = false
        private var pressDrag = false
        weak var swipeRecognizer: UIPanGestureRecognizer?
        private var swiped = false
        private enum TwoFingers { case undecided, scroll, pinch }
        private var twoFingers = TwoFingers.undecided
        /// The distance between the fingers must change by this part before two fingers are a pinch. Set by feel.
        private let pinchStart: CGFloat = 0.12
        private var last = CGPoint.zero
        private var scrolled: CGFloat = 0

        init(_ remote: Remote) { self.remote = remote }

        /// Fast motion travels further, slow motion stays exact.
        private func send(_ delta: CGPoint, velocity: CGPoint) {
            let gain = speed * (1 + min(hypot(velocity.x, velocity.y) / 1200, 2.5))
            remote.move(dx: delta.x * gain, dy: delta.y * gain)
        }

        @objc func move(_ pan: UIPanGestureRecognizer) {
            // A tap, then a touch that moves: a drag, as on a Mac trackpad with tap to drag.
            if pan.state == .began, Date().timeIntervalSince(lastTap) < 0.3 {
                tapDrag = true
                remote.send(.drag(down: true))
                Haptic.firm()
            }
            if tapDrag, pan.state == .ended || pan.state == .cancelled || pan.state == .failed {
                tapDrag = false
                remote.send(.drag(down: false))
                Haptic.tap()
            }
            let t = pan.translation(in: pan.view)
            pan.setTranslation(.zero, in: pan.view)
            guard !threeFingers else { return }
            send(t, velocity: pan.velocity(in: pan.view))
        }

        func touchLanded() { twoFingers = .undecided }

        func gestureRecognizer(_ first: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith second: UIGestureRecognizer) -> Bool {
            // Three fingers can start while a move or a scroll runs. Those stop sending while three fingers are down.
            if first === swipeRecognizer || second === swipeRecognizer { return true }
            // Only this pair: a pinch must not act while one finger moves or drags.
            return (first === pinchRecognizer && second === scrollRecognizer) || (first === scrollRecognizer && second === pinchRecognizer)
        }

        @objc func pinch(_ pinch: UIPinchGestureRecognizer) {
            if pinch.state == .ended || pinch.state == .cancelled || pinch.state == .failed {
                if zooming { zooming = false; remote.send(.magnify(amount: 0, phase: 4)) }
                return
            }
            guard pinch.state == .changed, !threeFingers else { return }
            // Fingers far apart: the scroll starts before the distance changed much.
            if twoFingers == .scroll, scrollTravel < 40, abs(pinch.scale - 1) > 0.2 {
                twoFingers = .pinch
                if scrollOpen { scrollOpen = false; remote.send(.scrollPhase(.ended)) }
            }
            guard twoFingers != .scroll else { return }
            if twoFingers == .undecided {
                guard abs(pinch.scale - 1) > pinchStart else { return }
                twoFingers = .pinch
            }
            if !zooming {
                zooming = true
                // The distance the fingers moved before this was a pinch is not zoom.
                pinch.scale = 1
                remote.send(.magnify(amount: 0, phase: 1))
                return
            }
            guard pinch.scale != 1 else { return }
            remote.send(.magnify(amount: pinch.scale - 1, phase: 2))
            pinch.scale = 1
        }

        @objc func swipe(_ pan: UIPanGestureRecognizer) {
            if pan.state == .began { swiped = false }
            let t = pan.translation(in: pan.view)
            // One action for one swipe, after the fingers moved 40 points.
            guard pan.state == .changed, !swiped, max(abs(t.x), abs(t.y)) > 40 else { return }
            swiped = true
            // As on a Mac trackpad: the fingers push the Spaces, so a swipe to the left shows the Space on the right.
            let code: UInt16 = abs(t.y) > abs(t.x) ? (t.y < 0 ? 126 : 125) : (t.x < 0 ? 124 : 123)
            remote.send(.key(code: code, modifiers: .control))
            Haptic.firm()
        }

        private var threeFingers: Bool { swipeRecognizer.map { $0.state == .began || $0.state == .changed } ?? false }

        @objc func scroll(_ pan: UIPanGestureRecognizer) {
            if pan.state == .began, twoFingers == .undecided {
                // The scale of a pinch that does not run now is from an older touch.
                let pinching = pinchRecognizer.map { $0.state == .began || $0.state == .changed } ?? false
                twoFingers = pinching && abs((pinchRecognizer?.scale ?? 1) - 1) > pinchStart ? .pinch : .scroll
                scrollTravel = 0
            }
            if pan.state == .ended || pan.state == .cancelled || pan.state == .failed {
                guard scrollOpen else { return }
                scrollOpen = false
                remote.send(.scrollPhase(.ended))
                if pan.state == .ended, twoFingers != .pinch {
                    let v = pan.velocity(in: pan.view)
                    remote.glide(dx: v.x * 2, dy: v.y * 2, phased: true)
                }
                return
            }
            guard twoFingers != .pinch, !threeFingers else { return }
            if !scrollOpen {
                scrollOpen = true
                remote.stopGlide()
                remote.send(.scrollPhase(.began))
            }
            let t = pan.translation(in: pan.view)
            pan.setTranslation(.zero, in: pan.view)
            // 2 is the scroll gain, set by feel.
            remote.scroll(dx: t.x * 2, dy: t.y * 2)
            scrolled += abs(t.x) + abs(t.y)
            scrollTravel += abs(t.x) + abs(t.y)
            if scrolled > 22 { scrolled = 0; Haptic.tick() }
        }

        @objc func tap() { remote.stopGlide(); remote.click(.left); lastTap = Date(); Haptic.tap() }
        @objc func rightTap() { remote.click(.right); Haptic.firm() }

        @objc func drag(_ press: UILongPressGestureRecognizer) {
            let point = press.location(in: press.view)
            switch press.state {
            case .began:
                last = point
                pressDrag = true
                remote.send(.mouse(button: .left, down: true))
                Haptic.firm()
            case .changed:
                send(CGPoint(x: point.x - last.x, y: point.y - last.y), velocity: .zero)
                last = point
            case .ended, .cancelled, .failed:
                pressDrag = false
                remote.send(.mouse(button: .left, down: false))
                Haptic.tap()
            default: break
            }
        }

        /// The view goes away in a gesture (the full screen button): the Mac must not keep a button or a gesture open.
        func release() {
            if pressDrag { remote.send(.mouse(button: .left, down: false)) }
            if tapDrag { remote.send(.drag(down: false)) }
            if scrollOpen { remote.send(.scrollPhase(.ended)) }
            if zooming { remote.send(.magnify(amount: 0, phase: 4)) }
            (pressDrag, tapDrag, scrollOpen, zooming) = (false, false, false, false)
        }
    }
}
