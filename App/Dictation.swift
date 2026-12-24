import AVFoundation
import Speech
import WingdeeKit

/// The built-in voice module: the phone turns speech into text and types it on the Mac. Needs nothing on the Mac.
final class Dictation {
    static let module = VoiceModuleInfo(id: "wingdee.dictation", name: "Dictation", hold: true, usesMic: false, canCancel: false)

    static var languages: [(id: String, name: String)] {
        SFSpeechRecognizer.supportedLocales()
            .map { ($0.identifier, Locale.current.localizedString(forIdentifier: $0.identifier) ?? $0.identifier) }
            .sorted { $0.1 < $1.1 }
    }

    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var wanted = false
    private var buffer = DictationBuffer()

    /// `ended` runs on the main queue when dictation stops by itself: with a message for a problem, with nil when the recognizer ended.
    /// `heard` gets the phrase that is not finished yet, to show on the phone. It is typed on the Mac when it is finished.
    func start(remote: Remote, heard: @escaping (String) -> Void, ended: @escaping (String?) -> Void) {
        wanted = true
        SFSpeechRecognizer.requestAuthorization { status in
            AVAudioApplication.requestRecordPermission { granted in
                DispatchQueue.main.async {
                    // The answers can come after the user released the button.
                    guard self.wanted, self.request == nil else { return }
                    guard status == .authorized, granted else {
                        self.wanted = false
                        return ended("Allow Speech Recognition and the microphone for Wingdee in iPhone Settings")
                    }
                    if let problem = self.begin(remote: remote, heard: heard, ended: ended) { self.stop(); ended(problem) }
                }
            }
        }
    }

    private func begin(remote: Remote, heard: @escaping (String) -> Void, ended: @escaping (String?) -> Void) -> String? {
        let language = UserDefaults.standard.string(forKey: "dictationLanguage") ?? ""
        guard let recognizer = language.isEmpty ? SFSpeechRecognizer() : SFSpeechRecognizer(locale: Locale(identifier: language)), recognizer.isAvailable else {
            return "Dictation is not available for this language now. Select another language in Settings."
        }
        // A talk that just ended can still wait for its last words. They are lost: the new talk has the microphone.
        task?.cancel()
        buffer = DictationBuffer()
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        // Keep the audio on the phone when the language allows it. Other languages go to Apple's servers; Settings says so.
        request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
        // Set before the microphone starts: if the start fails, stop() must find it and remove the tap.
        self.request = request
        do {
            let session = AVAudioSession.sharedInstance()
            SoundPlayer.micBusy = true
            try session.setCategory(.record, mode: .measurement)
            // A recording session mutes haptics by default; the hold buttons need them.
            try session.setAllowHapticsAndSystemSoundsDuringRecording(true)
            try session.setActive(true)
            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            // No input route, for example during a phone call. A tap with this format is a crash.
            guard format.sampleRate > 0 else { stop(); return "The microphone is not available now. Try again." }
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
                request.append(buffer)
                let level = buffer.level
                DispatchQueue.main.async { MicLevel.shared.push(level) }
            }
            try engine.start()
        } catch {
            Log.add("dictation: microphone did not start: \(error.localizedDescription)")
            stop()
            return "The microphone did not start. Try again."
        }
        Log.add("dictation on, \(recognizer.locale.identifier), on device \(recognizer.supportsOnDeviceRecognition)")
        task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            DispatchQueue.main.async {
                // A callback of an old talk must not type into the new one.
                guard let self, self.request === request || self.request == nil else { return }
                if let result {
                    // On the phone a phrase ends at each pause, marked by its metadata. On a server only the last result is final.
                    let text = self.buffer.hear(result.bestTranscription.formattedString, phraseEnd: result.isFinal || result.speechRecognitionMetadata != nil)
                    if !text.isEmpty { remote.send(.text(text)) }
                    heard(self.buffer.pending)
                }
                guard error != nil || result?.isFinal == true else { return }
                let rest = self.buffer.flush()
                if !rest.isEmpty { remote.send(.text(rest)) }
                heard("")
                self.task = nil
                // The recognizer ended while the button is still on, for example at the time limit of the server.
                if self.request === request {
                    Log.add("dictation ended by itself\(error.map { ": \($0.localizedDescription)" } ?? "")")
                    self.stop()
                    ended(error == nil ? nil : "Dictation stopped. Try again.")
                }
            }
        }
        return nil
    }

    /// Stops the microphone. The last words still arrive and are typed.
    func stop() {
        wanted = false
        guard let request else { return }
        self.request = nil
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        request.endAudio()
        MicLevel.shared.clear()
        SoundPlayer.micBusy = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
