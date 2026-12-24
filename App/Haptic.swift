import UIKit

/// One place for touch feedback, so each kind of action always feels the same.
enum Haptic {
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let rigid = UIImpactFeedbackGenerator(style: .rigid)
    private static let selection = UISelectionFeedbackGenerator()
    private static let notice = UINotificationFeedbackGenerator()

    /// A click or a key.
    static func tap() { light.impactOccurred() }
    /// Something is now held: drag start, right click.
    static func firm() { rigid.impactOccurred() }
    /// One step of a scroll, or a choice changed.
    static func tick() { selection.selectionChanged() }
    static func success() { notice.notificationOccurred(.success) }
    static func warning() { notice.notificationOccurred(.warning) }
    static func error() { notice.notificationOccurred(.error) }
}
