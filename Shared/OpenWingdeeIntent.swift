import AppIntents

/// Opens the remote. Used by the Control Center control, the Lock Screen, the Action button and Shortcuts.
struct OpenWingdeeIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Wingdee"
    static let description = IntentDescription("Opens the remote for your Mac.")
    static var supportedModes: IntentModes { .foreground }

    func perform() async throws -> some IntentResult { .result() }
}
