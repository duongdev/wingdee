import Foundation

/// pro: needs the purchase, from the day the owner turns the lock on. Until then every feature is free.
public enum Tier: String, Sendable { case free, pro }

/// An optional part of the app. The id is also its key in UserDefaults.
public struct Feature: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let about: String
    public let tier: Tier
    /// On or off for a user who never set it.
    public let standard: Bool
    /// The feature that must be on for this one to work.
    public let needs: String?

    public init(id: String, name: String, about: String, tier: Tier = .free, standard: Bool = true, needs: String? = nil) {
        self.id = id; self.name = name; self.about = about; self.tier = tier; self.standard = standard; self.needs = needs
    }
}

/// The one list of optional features. Settings, the presets and the Pro check read it.
public enum Features {
    public static let voice = Feature(id: "voice", name: "Voice", about: "A talk button for the voice tools on your Mac and for dictation.")
    public static let airPointer = Feature(id: "airPointer", name: "Air pointer", about: "Hold a button and turn your wrist to move the cursor, like a TV remote.")
    public static let raiseToTalk = Feature(
        id: "raiseToTalk", name: "Raise to talk",
        about: "Bring the top of the iPhone to your mouth to talk, and move it away to stop. The screen is off while it is near. It stops by itself after 10 seconds with no voice.",
        standard: false, needs: voice.id)
    public static let pushToSend = Feature(
        id: "pushToSend", name: "Push to send",
        about: "After a talk, push the iPhone away and stop it suddenly to press Return on the Mac. A countdown of 2 seconds covers the screen first: tap anywhere to cancel.",
        standard: false, needs: voice.id)

    public static let trackpadGestures = Feature(
        id: "trackpadGestures", name: "Pinch and three-finger swipes",
        about: "On the trackpad: pinch to zoom, swipe up with three fingers for Mission Control, down for the windows of the app, and left or right to change the Space. The swipes use the standard Mission Control shortcuts of the Mac.")

    public static let screen = Feature(
        id: "screen", name: "Mac screen",
        about: "A button at the top opens the screen of the Mac, with a trackpad to control it. On the Mac, turn on Allow remote desktop in the Wingdee Helper settings.", standard: false)

    public static let all = [voice, airPointer, raiseToTalk, pushToSend, trackpadGestures, screen]

    public static func feature(_ id: String?) -> Feature? { all.first { $0.id == id } }

    /// The user's switch, or the standard value if they never set it.
    public static func isSet(_ feature: Feature, in store: UserDefaults = .standard) -> Bool {
        // Not "as? Bool": a value from the launch arguments is a string.
        store.object(forKey: feature.id) == nil ? feature.standard : store.bool(forKey: feature.id)
    }

    /// On, and the feature it needs is on too.
    public static func isOn(_ feature: Feature, in store: UserDefaults = .standard) -> Bool {
        guard isSet(feature, in: store) else { return false }
        guard let parent = Features.feature(feature.needs) else { return true }
        return isOn(parent, in: store)
    }
}
