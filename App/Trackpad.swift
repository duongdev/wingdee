import SwiftUI
import UIKit

/// One finger moves, tap clicks, tap and then move drags, two-finger tap is a right click, two fingers scroll.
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
        // Two fingers, two taps: the smart zoom of the Mac. The right click waits a moment to see if a second tap comes.
        let smartZoom = UITapGestureRecognizer(target: c, action: #selector(Coordinator.smartZoom))
        smartZoom.numberOfTouchesRequired = 2
        smartZoom.numberOfTapsRequired = 2
        rightTap.require(toFail: smartZoom)
        let pinch = UIPinchGestureRecognizer(target: c, action: #selector(Coordinator.pinch))
        // A pinch and a scroll start the same way. Both run, and the coordinator decides which one the fingers do.
        pinch.delegate = c
        scroll.delegate = c
        c.pinchRecognizer = pinch
        c.scrollRecognizer = scroll
        c.optional = [pinch, smartZoom]
        // A pan and not swipe recognizers: a swipe recognizer loses to the move and scroll pans when one finger lands first.
        let swipe = UIPanGestureRecognizer(target: c, action: #selector(Coordinator.swipe))
        swipe.minimumNumberOfTouches = 3
        swipe.maximumNumberOfTouches = 3
        swipe.delegate = c
        c.swipeRecognizer = swipe
        c.optional.append(swipe)
        ([move, scroll, tap, rightTap] + c.optional).forEach(view.addGestureRecognizer)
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
            // Only the touches on this view: a thumb that holds a button must not hide the start of a new gesture here.
            onTouch(event?.touches(for: self)?.count == touches.count)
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
        weak var swipeRecognizer: UIPanGestureRecognizer?

        // One finger
        private var lastTap = Date.distantPast
        /// The left button is down for a tap-then-move drag.
        private var dragging = false

        // Two fingers
        private enum TwoFingers { case undecided, scroll, pinch }
        private var twoFingers = TwoFingers.undecided
        /// The distance between the fingers must change by this part before two fingers are a pinch. Set by feel.
        private let pinchStart: CGFloat = 0.12
        /// How far the scroll of this touch went. A scroll that just started can still become a pinch.
        private var scrollTravel: CGFloat = 0
        private var sinceDetent: CGFloat = 0
        /// The Mac got the start of a two-finger scroll and waits for its end.
        private var scrollOpen = false
        /// The Mac got the start of a zoom gesture and waits for its end.
        private var zooming = false
        /// This two-finger touch opened Notification Centre. It does not scroll.
        private var edgeSwipe = false

        // Three fingers
        private var swiped = false
        private var threeFingers: Bool { swipeRecognizer.map { $0.state == .began || $0.state == .changed } ?? false }

        init(_ remote: Remote) { self.remote = remote }

        func touchLanded() { twoFingers = .undecided; Haptic.prepare() }

        func gestureRecognizer(_ first: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith second: UIGestureRecognizer) -> Bool {
            // Three fingers can start while a move or a scroll runs. Those stop sending while three fingers are down.
            if first === swipeRecognizer || second === swipeRecognizer { return true }
            // Only this pair: a pinch must not act while one finger moves or drags.
            return (first === pinchRecognizer && second === scrollRecognizer) || (first === scrollRecognizer && second === pinchRecognizer)
        }

        /// The view goes away in a gesture (the full screen button): the Mac must not keep a button or a gesture open.
        func release() {
            endDrag()
            endScroll()
            endZoom()
        }

        // MARK: One finger: move, click, drag

        @objc func tap() { remote.stopGlide(); remote.click(.left); lastTap = Date(); Haptic.tap() }
        @objc func rightTap() { remote.click(.right); Haptic.firm() }

        @objc func move(_ pan: UIPanGestureRecognizer) {
            switch pan.state {
            case .began:
                // A tap, then a touch that moves: a drag, as on a Mac trackpad with tap to drag.
                if Date().timeIntervalSince(lastTap) < 0.35 {
                    dragging = true
                    // shortcut: the button goes on TCP and the moves on UDP, so on a path with loss a drag can start a little off; send the button on both if that shows in use.
                    remote.send(.drag(down: true))
                    Haptic.firm()
                }
            case .ended, .cancelled, .failed:
                if dragging { Haptic.release() }
                endDrag()
                return
            default: break
            }
            let t = pan.translation(in: pan.view)
            pan.setTranslation(.zero, in: pan.view)
            guard !threeFingers else { return }
            // Fast motion travels further, slow motion stays exact.
            let v = pan.velocity(in: pan.view)
            let gain = speed * (1 + min(hypot(v.x, v.y) / 1200, 2.5))
            remote.move(dx: t.x * gain, dy: t.y * gain)
        }

        private func endDrag() {
            guard dragging else { return }
            dragging = false
            remote.send(.drag(down: false))
        }

        // MARK: Two fingers: scroll or pinch

        @objc func scroll(_ pan: UIPanGestureRecognizer) {
            if pan.state == .began, twoFingers == .undecided {
                // The scale of a pinch that does not run now is from an older touch.
                let pinching = pinchRecognizer.map { $0.state == .began || $0.state == .changed } ?? false
                twoFingers = pinching && abs((pinchRecognizer?.scale ?? 1) - 1) > pinchStart ? .pinch : .scroll
                scrollTravel = 0
            }
            if pan.state == .began {
                // Two fingers that start at the right edge and move left: Notification Centre, as on a Mac trackpad.
                let width = pan.view?.bounds.width ?? 0, v = pan.velocity(in: pan.view)
                // The gesture starts after the fingers moved some points, so the move is taken off. 56 points: a finger is wide, and its centre is not at the edge.
                let moved = pan.translation(in: pan.view).x
                let atEdge = (0..<pan.numberOfTouches).contains { pan.location(ofTouch: $0, in: pan.view).x - moved > width - 56 }
                edgeSwipe = twoFingers != .pinch && atEdge && v.x < 0 && abs(v.x) > abs(v.y)
                if edgeSwipe { remote.send(.system(.notifications)); Haptic.firm() }
            }
            if pan.state == .ended || pan.state == .cancelled || pan.state == .failed {
                edgeSwipe = false
                guard scrollOpen else { return }
                endScroll()
                if pan.state == .ended, twoFingers != .pinch {
                    let v = pan.velocity(in: pan.view)
                    remote.glide(dx: v.x * 2, dy: v.y * 2, phased: true)
                }
                return
            }
            guard twoFingers != .pinch, !threeFingers, !edgeSwipe else { return }
            if !scrollOpen {
                scrollOpen = true
                sinceDetent = 0
                remote.stopGlide()
                remote.send(.scrollPhase(.began))
            }
            let t = pan.translation(in: pan.view)
            pan.setTranslation(.zero, in: pan.view)
            // 2 is the scroll gain, set by feel.
            remote.scroll(dx: t.x * 2, dy: t.y * 2)
            let travel = abs(t.x) + abs(t.y)
            scrollTravel += travel
            sinceDetent += travel
            // A soft step now and then: the hand knows that the Mac scrolls, with no buzz.
            if sinceDetent > 48 { sinceDetent = 0; Haptic.detent() }
        }

        private func endScroll() {
            guard scrollOpen else { return }
            scrollOpen = false
            remote.send(.scrollPhase(.ended))
        }

        @objc func pinch(_ pinch: UIPinchGestureRecognizer) {
            if pinch.state == .ended || pinch.state == .cancelled || pinch.state == .failed { endZoom(); return }
            guard pinch.state == .changed, !threeFingers, !edgeSwipe else { return }
            // Fingers far apart: the scroll starts before the distance changed much.
            if twoFingers == .scroll, scrollTravel < 40, abs(pinch.scale - 1) > 0.2 {
                twoFingers = .pinch
                endScroll()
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
                Haptic.tick()
                return
            }
            guard pinch.scale != 1 else { return }
            remote.send(.magnify(amount: pinch.scale - 1, phase: 2))
            pinch.scale = 1
        }

        private func endZoom() {
            guard zooming else { return }
            zooming = false
            remote.send(.magnify(amount: 0, phase: 4))
        }

        @objc func smartZoom(_ tap: UITapGestureRecognizer) {
            remote.send(.smartZoom)
            Haptic.tick()
        }

        // MARK: Three fingers: Mission Control and Spaces

        @objc func swipe(_ pan: UIPanGestureRecognizer) {
            // Two fingers that moved before the third landed started a scroll. End it, so the lift gives no glide.
            if pan.state == .began { swiped = false; endScroll() }
            let t = pan.translation(in: pan.view)
            // One action for one swipe, after the fingers moved 40 points.
            guard pan.state == .changed, !swiped, max(abs(t.x), abs(t.y)) > 40 else { return }
            swiped = true
            // As on a Mac trackpad: the fingers push the Spaces, so a swipe to the left shows the Space on the right.
            let code: UInt16 = abs(t.y) > abs(t.x) ? (t.y < 0 ? 126 : 125) : (t.x < 0 ? 124 : 123)
            remote.send(.key(code: code, modifiers: .control))
            Haptic.firm()
        }
    }
}
