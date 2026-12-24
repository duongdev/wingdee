import AppKit
import IOKit.pwr_mgt
import Network
import ScreenCaptureKit
import VideoToolbox
import WingdeeKit

/// Sends the picture of the main display to one paired phone: capture, hardware HEVC, one TLS connection.
/// The capture runs only while a phone is connected to this port.
private struct CoverError: LocalizedError {
    var errorDescription: String? { "the capture does not list the privacy cover" }
}

final class ScreenServer: NSObject, SCStreamOutput, SCStreamDelegate {
    private var listener: NWListener?
    private var viewer: NWConnection?
    /// Connections whose handshake is not complete. A stop must close them too, or one could get the picture after the switch went off.
    private var pending: [ObjectIdentifier: NWConnection] = [:]
    private var stream: SCStream?
    /// The desktop size the phone asked for. Zero: the main display as it is.
    private var wanted = CGSize.zero
    private var virtual: VirtualDisplay?
    private var stalled = Date()
    private var awake: IOPMAssertionID = 0
    private var wake: IOPMAssertionID = 0
    /// Counts the starts, so a start that an end or a new size made old does nothing.
    private var run = 0
    /// Frames given to the connection that it has not sent yet. Main queue.
    private var waiting = 0
    /// The phone is late: frames are thrown away until a key frame can go out. Main queue.
    private var dropping = false
    /// The quality for this path. Main queue.
    private var rate = LinkRate()
    /// 60, or 120 when the phone asked for it. Main queue.
    private var maxFrames = 60
    private var rateTimer: Timer?
    private var rateQuiet = Date.distantPast
    private var worstBacklog = 0
    private var lag: (ms: Int, at: Date)?
    // Capture queue.
    private var frameGap = 0.0
    private weak var encoderStream: SCStream?
    private var lastImage: CVPixelBuffer?
    /// A copy of the bit rate for a new encoder (the phone turned: new size, same path).
    private var bitRateNow = LinkRate().bitRate
    private var frameRateNow = LinkRate().frameRate
    private var lastFrame = 0.0
    private var encoder: VTCompressionSession?
    private var wantKey = true
    private let queue = DispatchQueue(label: "dev.duong.wingdee.screen")

    var port: UInt16? { listener?.port?.rawValue }
    static var allowed: Bool { CGPreflightScreenCaptureAccess() }

    func start(key: Data, ready: @escaping () -> Void) {
        stop()
        guard let listener = try? NWListener(using: Secure.parameters(key: key, udp: false)) else { Log.add("screen listener did not start"); return }
        listener.stateUpdateHandler = { if case .ready = $0 { ready() } }
        listener.newConnectionHandler = { [weak self, weak listener] connection in
            guard let self, let listener, self.listener === listener else { connection.cancel(); return }
            self.pending[ObjectIdentifier(connection)] = connection
            connection.stateUpdateHandler = { [weak self, weak connection] state in
                guard let self, let connection else { return }
                switch state {
                case .ready:
                    // Only a phone with the pairing key gets here. The newest one gets the picture.
                    guard self.pending.removeValue(forKey: ObjectIdentifier(connection)) != nil else { connection.cancel(); return }
                    Log.add("screen viewer connected")
                    // No lock call on this macOS: no session, because it would end with the Mac open.
                    if UserDefaults.standard.object(forKey: "lockAtEnd") as? Bool ?? true, !MacLock.canLock { Log.add("no lock call on this macOS: session refused"); connection.cancel(); return }
                    // No input lock (the Accessibility permission went away): no session, because the keyboard of the Mac would work under the cover.
                    self.armInputLock()
                    if UserDefaults.standard.object(forKey: "inputLock") as? Bool ?? true, !InputLock.shared.isOn {
                        Log.add("no input lock: session refused")
                        connection.cancel()
                        // A session that runs has no lock now, too.
                        self.viewer?.cancel()
                        return
                    }
                    self.viewer?.cancel()
                    self.setSound(false)
                    self.soundWaiting = 0
                    self.viewer = connection
                    self.sessionBegan()
                    self.waiting = 0
                    self.dropping = false
                    self.capture()
                    self.watch(connection)
                case .failed, .cancelled:
                    self.pending[ObjectIdentifier(connection)] = nil
                    if self.viewer === connection { Log.add("screen viewer left"); self.viewer = nil; self.sessionEnded() }
                default: break
                }
            }
            connection.start(queue: .main)
            // No handshake in 5 seconds: wrong key, or not Wingdee.
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self, weak connection] in
                if let connection, self?.pending.removeValue(forKey: ObjectIdentifier(connection)) != nil { connection.cancel() }
            }
        }
        listener.start(queue: .main)
        self.listener = listener
    }

    func stop() {
        listener?.cancel(); listener = nil
        pending.values.forEach { $0.cancel() }
        pending = [:]
        let had = viewer != nil
        viewer?.cancel(); viewer = nil
        if had { sessionEnded() } else { endCapture() }
    }

    /// Called when the state of a session changes, so the phone can learn if the Mac is locked.
    var onChange: (() -> Void)?
    var inSession: Bool { viewer != nil }

    /// The phone says how late it shows the frames.
    func setLag(_ ms: Int) { lag = (max(0, ms), Date()) }

    private func watchRate() {
        rate = LinkRate(maxFrames: maxFrames)
        let top = rate
        worstBacklog = 0
        lag = nil
        queue.async {
            self.frameGap = 0
            self.bitRateNow = top.bitRate
            self.frameRateNow = top.frameRate
            // A viewer that replaced the old one keeps the stream and the encoder: they must go back to the top step too.
            guard let encoder = self.encoder else { return }
            VTSessionSetProperty(encoder, key: kVTCompressionPropertyKey_AverageBitRate, value: self.bitRateNow as CFNumber)
            VTSessionSetProperty(encoder, key: kVTCompressionPropertyKey_ExpectedFrameRate, value: top.frameRate as CFNumber)
        }
        rateTimer?.invalidate()
        rateTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self, self.viewer != nil else { return }
            // The input lock must hold for all of the session. The system can turn it off; one try to get it back, then the session ends and the Mac locks.
            if UserDefaults.standard.object(forKey: "inputLock") as? Bool ?? true, !InputLock.shared.isOn {
                InputLock.shared.start()
                if !InputLock.shared.isOn { Log.add("the input lock went away: the session ends"); self.viewer?.cancel(); return }
            }
            // The first seconds of a stream say nothing about the path: the first frame is large and the display settles.
            guard Date() > self.rateQuiet else { self.worstBacklog = 0; return }
            let fresh = self.lag.flatMap { Date().timeIntervalSince($0.at) < 3 ? $0.ms : nil }
            let changed = self.rate.report(lag: fresh, backlog: self.dropping ? 9 : self.worstBacklog, now: Date().timeIntervalSinceReferenceDate)
            self.worstBacklog = 0
            guard changed else { return }
            let bits = self.rate.bitRate, frames = self.rate.frameRate, most = self.maxFrames
            Log.add("screen quality: \(bits / 1000) kbit/s, \(frames) frames/s (lag \(fresh.map { "\($0) ms" } ?? "not known"))")
            self.queue.async {
                // A little under the gap, so a frame that comes a moment early is not thrown away.
                self.frameGap = frames >= most ? 0 : 0.9 / Double(frames)
                self.bitRateNow = bits
                self.frameRateNow = frames
                guard let encoder = self.encoder else { return }
                VTSessionSetProperty(encoder, key: kVTCompressionPropertyKey_AverageBitRate, value: bits as CFNumber)
                VTSessionSetProperty(encoder, key: kVTCompressionPropertyKey_ExpectedFrameRate, value: frames as CFNumber)
            }
        }
    }

    private func armInputLock() {
        InputLock.shared.onExit = { [weak self] in
            Log.add("escape held at the Mac: the session ends")
            self?.viewer?.cancel()
        }
        InputLock.shared.onInput = { MainActor.assumeIsolated { Brightness.peek() } }
        InputLock.shared.start()
    }

    private func sessionBegan() {
        watchRate()
        // A display that sleeps gives no picture, and the system does not add or remove a display while it sleeps. Wake it and keep it awake.
        // Given the old id, the system uses it again: one assertion for a session, not one for each start.
        IOPMAssertionDeclareUserActivity("Wingdee session" as CFString, kIOPMUserActiveLocal, &wake)
        if awake == 0 { IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn), "Wingdee session" as CFString, &awake) }
        onChange?()
    }

    /// For any reason: End on the phone, a drop, Escape at the Mac, remote desktop off.
    private func sessionEnded() {
        rateTimer?.invalidate(); rateTimer = nil
        // The next phone says again what it wants.
        maxFrames = 60
        setSound(false)
        if awake != 0 { IOPMAssertionRelease(awake); awake = 0 }
        // The wake lasts some minutes by itself. Released here, the display can sleep at its normal time after a session.
        if wake != 0 { IOPMAssertionRelease(wake); wake = 0 }
        guard UserDefaults.standard.object(forKey: "lockAtEnd") as? Bool ?? true else { InputLock.shared.stop(); endCapture(); onChange?(); return }
        // Lock first. The cover, the dark displays and the input lock stay until the lock screen is up.
        // The virtual display stays too: a change of resolution moves the cover for a moment and shows the desktop.
        MacLock.lock()
        endCapture(keepDark: true, keepDisplay: true)
        release(after: 0)
    }

    private func release(after tries: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            guard let self, self.viewer == nil else { return }
            // shortcut: after 5 seconds without a lock the Mac is released unlocked, because a keyboard that stays dead locks the owner out; add a second lock method if this log line ever shows.
            guard MacLock.locked || tries >= 20 else {
                if tries % 4 == 3 { MacLock.lock() }
                self.release(after: tries + 1)
                return
            }
            if !MacLock.locked { Log.add("the Mac did NOT lock in 5 seconds: released unlocked") }
            // The lock screen needs a moment to draw.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                guard let self, self.viewer == nil else { return }
                if !MacLock.locked, tries < 20 { self.release(after: tries + 1); return }
                InputLock.shared.stop()
                self.virtual = nil
                // The displays go back to their own resolution under the cover, then light up.
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
                    guard let self, self.viewer == nil else { return }
                    Brightness.restore()
                    Cover.hide()
                    self.onChange?()
                }
            }
        }
    }

    /// The phone sends nothing. A receive that ends means it left.
    private func watch(_ connection: NWConnection) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1024) { [weak self, weak connection] _, _, isComplete, error in
            guard let connection else { return }
            if isComplete || error != nil { connection.cancel() } else { self?.watch(connection) }
        }
    }

    /// The display, the capture and the quality steps are made for this rate, so a change starts the capture again.
    func setMaxFrames(_ frames: Int) {
        let frames = frames >= 120 ? 120 : 60
        guard frames != maxFrames else { return }
        maxFrames = frames
        guard viewer != nil else { return }
        watchRate()
        endCapture(keepDark: true)
        capture()
    }

    /// The phone changed posture, or selected another size.
    func resize(_ size: CGSize) {
        // Even numbers in a sane range. Anything else means: no virtual display.
        let ok = (640...3840).contains(Int(size.width)) && (400...2400).contains(Int(size.height))
        let size = ok ? CGSize(width: Int(size.width) / 2 * 2, height: Int(size.height) / 2 * 2) : .zero
        guard size != wanted else { return }
        wanted = size
        // The displays stay dark between the two: a change of posture must not show the screen for a moment.
        if viewer != nil { endCapture(keepDark: true); capture() }
    }

    private func capture() {
        rateQuiet = Date().addingTimeInterval(5)
        guard stream == nil else { queue.async { self.wantKey = true }; return }
        run += 1
        let run = run
        Task { @MainActor in
            do {
                var target = CGMainDisplayID()
                if wanted != .zero, let made = VirtualDisplay(points: wanted, refreshRate: maxFrames) {
                    virtual = made
                    target = made.id
                }
                // A new display needs a moment before the system lists it.
                var display: SCDisplay?
                for _ in 0..<10 where display == nil {
                    display = try await SCShareableContent.current.displays.first { $0.displayID == target }
                    if display == nil { try await Task.sleep(for: .milliseconds(300)) }
                }
                guard run == self.run, viewer != nil, stream == nil, let display else {
                    Log.add("screen capture: no start (display found: \(display != nil), viewer: \(viewer != nil), current: \(run == self.run))")
                    // No picture will come. End, so the phone does not wait and the input lock does not stay on.
                    if run == self.run { virtual = nil; viewer?.cancel() }
                    return
                }
                virtual?.activate()
                // Before the first frame goes out, also when the phone asked for the Mac display as it is.
                Brightness.dimAll(except: virtual?.id)
                Cover.show()
                // The cover must be in the list, so the capture can leave it out. If it is not, the phone would get black or the displays would show the session: no session then.
                var covers: [SCWindow] = []
                for _ in 0..<15 {
                    let listed = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false).windows
                    // A start that an end or a new size made old must not touch the cover.
                    guard run == self.run, viewer != nil, stream == nil else { return }
                    // Read again each time: a display that settles can change the cover windows.
                    let ids = Cover.windowIDs
                    covers = listed.filter { ids.contains($0.windowID) }
                    if covers.count == ids.count { break }
                    try await Task.sleep(for: .milliseconds(100))
                    guard run == self.run, viewer != nil, stream == nil else { return }
                }
                Log.add("screen capture: cover windows \(Cover.windowIDs.count), listed \(covers.count)")
                guard covers.count == Cover.windowIDs.count else { throw CoverError() }
                let mode = CGDisplayCopyDisplayMode(display.displayID)
                var width = mode?.pixelWidth ?? display.width, height = mode?.pixelHeight ?? display.height
                // A real display can be very large. The virtual one already has the size the phone asked for.
                if virtual == nil, width > 2560 { height = height * 2560 / width / 2 * 2; width = 2560 }
                let config = SCStreamConfiguration()
                config.width = width
                config.height = height
                config.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(maxFrames))
                config.pixelFormat = kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
                config.showsCursor = true
                config.queueDepth = 3
                let stream = SCStream(filter: SCContentFilter(display: display, excludingWindows: covers), configuration: config, delegate: self)
                try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
                self.stream = stream
                try await stream.startCapture()
                Log.add("screen capture started, \(width) x \(height)\(virtual == nil ? "" : ", virtual display")")
            } catch {
                Log.add("screen capture did not start: \(error.localizedDescription)")
                guard run == self.run else { return }
                stream = nil
                // The end of the session undoes the rest in the right order: lock first, then the display, the brightness and the cover.
                viewer?.cancel()
            }
        }
    }

    private func endCapture(keepDark: Bool = false, keepDisplay: Bool = false) {
        run += 1
        // The real displays stop the mirror and the virtual display goes away.
        if !keepDisplay { virtual = nil }
        if !keepDark { Brightness.restore(); MainActor.assumeIsolated { Cover.hide() } }
        guard let stream else { return }
        self.stream = nil
        stream.stopCapture { _ in }
        queue.async {
            if let encoder = self.encoder { VTCompressionSessionInvalidate(encoder) }
            self.encoder = nil
            self.lastImage = nil
            self.wantKey = true
        }
        Log.add("screen capture stopped")
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        DispatchQueue.main.async {
            Log.add("screen capture stopped by the system: \(error.localizedDescription)")
            if self.stream === stream { self.stream = nil; self.viewer?.cancel() }
        }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType) {
        // A frame with no picture says only that nothing changed.
        guard type == .screen else { return }
        // The encoder belongs to one stream. A new stream (new size, new session, the system stopped the old one) starts with a new encoder and a key frame.
        if stream !== encoderStream {
            if let encoder { VTCompressionSessionInvalidate(encoder) }
            encoder = nil
            encoderStream = stream
            lastImage = nil
            wantKey = true
        }
        // A still screen gives frames with no picture. When a key frame is due (after a drop, for a new viewer), the last picture goes out again.
        guard let image = sample.imageBuffer ?? (wantKey ? lastImage : nil) else { return }
        lastImage = image
        // A slow path gets fewer frames.
        let time = sample.presentationTimeStamp.seconds
        guard wantKey || frameGap == 0 || time - lastFrame >= frameGap || time < lastFrame else { return }
        lastFrame = time
        if encoder == nil { encoder = Self.makeEncoder(width: CVPixelBufferGetWidth(image), height: CVPixelBufferGetHeight(image), bitRate: bitRateNow, frameRate: frameRateNow) }
        guard let encoder else {
            // Too large for the encoder, for example. End, so the Mac does not stay dark with no picture on the phone.
            DispatchQueue.main.async { if self.stream === stream { self.viewer?.cancel() } }
            return
        }
        let properties = wantKey ? [kVTEncodeFrameOptionKey_ForceKeyFrame: true] as CFDictionary : nil
        wantKey = false
        let capturedAt = Date().timeIntervalSince1970
        VTCompressionSessionEncodeFrame(encoder, imageBuffer: image, presentationTimeStamp: sample.presentationTimeStamp, duration: .invalid, frameProperties: properties, infoFlagsOut: nil) { [weak self] status, _, encoded in
            guard status == noErr, let encoded, let frame = Self.frame(from: encoded, capturedAt: capturedAt) else { return }
            DispatchQueue.main.async { self?.send(frame) }
        }
    }

    // MARK: Sound

    private let sound = SoundTap()
    private var soundWanted = false
    /// Sound packets given to the connection and not sent yet.
    private var soundWaiting = 0
    private var soundChecked = Date.distantPast
    private var soundAllowed = false

    func askForSound() { sound.ask() }

    func setSound(_ on: Bool) {
        soundWanted = on
        guard on, viewer != nil, UserDefaults.standard.object(forKey: "screenSound") as? Bool ?? true else { sound.stop(); return }
        sound.start { [weak self] packet in DispatchQueue.main.async { self?.send(sound: packet) } }
    }

    private func send(sound packet: Data) {
        // Late sound is worse than no sound: none goes out while the phone is behind.
        guard let viewer, soundWanted, waiting <= 2, !dropping, soundWaiting < 8 else { return }
        // The lock state costs a call to the system, so it is read once a second. A locked Mac gives no sound, and the setting counts at once.
        if Date().timeIntervalSince(soundChecked) > 1 {
            soundChecked = Date()
            soundAllowed = !MacLock.locked && UserDefaults.standard.object(forKey: "screenSound") as? Bool ?? true
        }
        guard soundAllowed else { return }
        soundWaiting += 1
        viewer.send(content: packet, completion: .contentProcessed { [weak self, weak viewer] _ in
            if let self, self.viewer === viewer { self.soundWaiting -= 1 }
        })
    }

    private func send(_ frame: VideoFrame) {
        guard let viewer else { return }
        // A frame needs the one before it. After one is thrown away, only a key frame can follow.
        if waiting > 4, !dropping { dropping = true; stalled = Date() }
        if dropping {
            guard frame.key, waiting <= 1 else {
                // A phone that went away without a close takes nothing. End, so the displays of the Mac come back.
                if Date().timeIntervalSince(stalled) > 10 { Log.add("screen viewer takes no frames: ended"); DispatchQueue.main.async { viewer.cancel() } }
                queue.async { self.wantKey = true }
                return
            }
            dropping = false
        }
        waiting += 1
        worstBacklog = max(worstBacklog, waiting)
        viewer.send(content: VideoFrameReader.packet(frame), completion: .contentProcessed { [weak self, weak viewer] _ in
            if let self, self.viewer === viewer { self.waiting -= 1 }
        })
    }

    private static func makeEncoder(width: Int, height: Int, bitRate: Int, frameRate: Int) -> VTCompressionSession? {
        var session: VTCompressionSession?
        // Low-latency rate control gives one frame out for one frame in, with no wait.
        let lowLatency = [kVTVideoEncoderSpecification_EnableLowLatencyRateControl: true] as CFDictionary
        for specification in [lowLatency, nil] where session == nil {
            // shortcut: HEVC only; every Apple silicon Mac encodes it. Add H.264 for an Intel Mac that does not.
            VTCompressionSessionCreate(allocator: nil, width: Int32(width), height: Int32(height), codecType: kCMVideoCodecType_HEVC, encoderSpecification: specification,
                                       imageBufferAttributes: nil, compressedDataAllocator: nil, outputCallback: nil, refcon: nil, compressionSessionOut: &session)
        }
        guard let session else { Log.add("the screen encoder did not start"); return nil }
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_RealTime, value: kCFBooleanTrue)
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_AllowFrameReordering, value: kCFBooleanFalse)
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_ProfileLevel, value: kVTProfileLevel_HEVC_Main_AutoLevel)
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_AverageBitRate, value: bitRate as CFNumber)
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_ExpectedFrameRate, value: frameRate as CFNumber)
        // Key frames are large. They go out only at the start and after a drop.
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_MaxKeyFrameInterval, value: 36000 as CFNumber)
        VTCompressionSessionPrepareToEncodeFrames(session)
        return session
    }

    private static func frame(from sample: CMSampleBuffer, capturedAt: Double) -> VideoFrame? {
        guard let block = sample.dataBuffer, let format = sample.formatDescription else { return nil }
        let attachments = (CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false) as? [[CFString: Any]])?.first
        let key = !(attachments?[kCMSampleAttachmentKey_NotSync] as? Bool ?? false)
        var sets: [Data] = []
        if key {
            var count = 0
            CMVideoFormatDescriptionGetHEVCParameterSetAtIndex(format, parameterSetIndex: 0, parameterSetPointerOut: nil, parameterSetSizeOut: nil, parameterSetCountOut: &count, nalUnitHeaderLengthOut: nil)
            for index in 0..<count {
                var pointer: UnsafePointer<UInt8>?
                var size = 0
                guard CMVideoFormatDescriptionGetHEVCParameterSetAtIndex(format, parameterSetIndex: index, parameterSetPointerOut: &pointer, parameterSetSizeOut: &size, parameterSetCountOut: nil, nalUnitHeaderLengthOut: nil) == noErr,
                      let pointer else { return nil }
                sets.append(Data(bytes: pointer, count: size))
            }
        }
        var data = Data(count: CMBlockBufferGetDataLength(block))
        let copied = data.withUnsafeMutableBytes { CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: $0.count, destination: $0.baseAddress!) }
        guard copied == noErr, !data.isEmpty else { return nil }
        return VideoFrame(key: key, capturedAt: capturedAt, parameterSets: sets, data: data)
    }
}
