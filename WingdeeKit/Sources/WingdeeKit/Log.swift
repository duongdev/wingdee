import Foundation
import os

/// Debug log for connection problems. Goes to the system log and to a short list the apps can show and copy.
/// Never pass the pairing key or typed text to it.
public enum Log {
    private static let logger = Logger(subsystem: "dev.duong.wingdee", category: "link")
    private static let lock = NSLock()
    private static var lines: [String] = []
    private static let time: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss.SSS"
        return formatter
    }()

    public static func add(_ text: String) {
        logger.log("\(text, privacy: .public)")
        lock.lock(); defer { lock.unlock() }
        lines.append("\(time.string(from: Date())) \(text)")
        if lines.count > 300 { lines.removeFirst(lines.count - 300) }
    }

    public static var text: String {
        lock.lock(); defer { lock.unlock() }
        return lines.joined(separator: "\n")
    }
}
