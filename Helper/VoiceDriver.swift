import CryptoKit
import Foundation
import WingdeeKit

/// Installs the BlackHole 2ch audio driver with one admin password prompt, and loads it without a Mac restart.
/// The installer comes from its maker and must match the pinned hash, so the helper does not ship GPL code.
enum VoiceDriver {
    private static let package = URL(string: "https://existential.audio/downloads/BlackHole2ch-0.7.1.pkg")!
    private static let sha256 = "57b540f27a3e29c37e310e01bee0fdfab76733087e47f997ef9dccf851400dcf"
    // The audio service loads new drivers only when it starts.
    private static let reload = "/usr/bin/killall coreaudiod"

    static var installed: Bool { FileManager.default.fileExists(atPath: "/Library/Audio/Plug-Ins/HAL/BlackHole2ch.driver") }

    /// Calls back on the main queue with nil on success, or a sentence for the user.
    static func install(done: @escaping (String?) -> Void) {
        let finish = { (error: String?) in
            Log.add("voice driver: \(error ?? "installed and audio service restarted")")
            DispatchQueue.main.async { done(error) }
        }
        if installed {
            DispatchQueue.global().async { finish(runAsAdmin(reload)) }
            return
        }
        Log.add("voice driver: download")
        URLSession.shared.downloadTask(with: package) { file, _, error in
            guard let file, let data = try? Data(contentsOf: file) else {
                finish("Download failed: \(error?.localizedDescription ?? "no data"). Check the internet connection.")
                return
            }
            guard SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() == sha256 else {
                finish("The downloaded installer is not the expected file. Nothing was installed.")
                return
            }
            // Root copies the file to a folder only root can change, checks the hash again, then installs that copy.
            let script = "T=$(/usr/bin/mktemp -d) && /bin/cp '\(file.path)' $T/driver.pkg"
                + " && [ \"$(/usr/bin/shasum -a 256 $T/driver.pkg | /usr/bin/cut -d' ' -f1)\" = \(sha256) ]"
                + " && /usr/sbin/installer -pkg $T/driver.pkg -target /; R=$?; /bin/rm -rf $T; [ $R = 0 ] && \(reload)"
            finish(runAsAdmin(script))
        }.resume()
    }

    private static func runAsAdmin(_ script: String) -> String? {
        let quoted = script.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", "do shell script \"\(quoted)\" with prompt \"Wingdee Helper wants to install the audio driver for the phone microphone.\" with administrator privileges"]
        let pipe = Pipe()
        process.standardError = pipe
        do { try process.run() } catch { return "The install did not start: \(error.localizedDescription)" }
        process.waitUntilExit()
        if process.terminationStatus == 0 { return nil }
        let message = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        return message.contains("-128") ? "You cancelled the password prompt." : "The install failed. \(message.trimmingCharacters(in: .whitespacesAndNewlines))"
    }
}
