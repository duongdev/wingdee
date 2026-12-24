import Foundation

enum Cast {
    /// Starts or stops screen mirroring to the Apple TV with this name. Calls back with success.
    static func toggle(target: String, on: Bool, done: @escaping (Bool) -> Void) {
        done(false) // Filled in by issue 07.
    }
}
