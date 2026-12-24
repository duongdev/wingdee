import UIKit

/// One place for touch feedback, so each kind of action always feels the same.
enum Haptic {
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let rigid = UIImpactFeedbackGenerator(style: .rigid)
    private static let soft = UIImpactFeedbackGenerator(style: .soft)
    private static let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private static let selection = UISelectionFeedbackGenerator()
    private static let notice = UINotificationFeedbackGenerator()

    /// A click or a key.
    static func tap() { light.impactOccurred() }
    /// Something is now held: drag start, right click.
    static func firm() { rigid.impactOccurred() }
    /// Something held is let go: the end of a drag.
    static func release() { soft.impactOccurred(intensity: 0.7) }
    /// A stretch of trackpad scroll. Much weaker than a click, so a long scroll does not buzz.
    static func detent() { soft.impactOccurred(intensity: 0.35) }
    /// Wakes the engine when a finger lands, so the first feedback has no delay.
    static func prepare() { light.prepare(); rigid.prepare(); soft.prepare() }
    /// One step of a scroll, or a choice changed.
    static func tick() { selection.selectionChanged() }
    /// Raise to talk has no screen to look at, so start and stop must be clear and different in the hand.
    /// Start: soft then strong, it goes up. Stop: strong then soft, it goes down.
    static func talkOn() { pair(0.5, 1) }
    static func talkOff() { pair(1, 0.4) }
    /// One second of the send countdown.
    static func count() { heavy.impactOccurred(intensity: 0.8) }
    private static func pair(_ first: CGFloat, _ second: CGFloat) {
        heavy.impactOccurred(intensity: first)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { heavy.impactOccurred(intensity: second) }
    }
    static func success() { notice.notificationOccurred(.success) }
    static func warning() { notice.notificationOccurred(.warning) }
    static func error() { notice.notificationOccurred(.error) }
}
