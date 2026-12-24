import AVFoundation
import WingdeeKit
import CoreAudio

/// The parts of Core Audio the helper needs: find a device, read and set the default input.
enum AudioDevices {
    private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }

    static var all: [AudioDeviceID] {
        var addr = address(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &ids) == noErr else { return [] }
        return ids
    }

    static func name(_ id: AudioDeviceID) -> String {
        var addr = address(kAudioObjectPropertyName)
        var name: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &name) == noErr else { return "" }
        return (name?.takeRetainedValue() as String?) ?? ""
    }

    // shortcut: found by name; add a device picker in Settings if someone uses another virtual microphone.
    static var blackHole: AudioDeviceID? { all.first { name($0).contains("BlackHole") } }

    static var defaultInput: AudioDeviceID? {
        get {
            var addr = address(kAudioHardwarePropertyDefaultInputDevice)
            var id = AudioDeviceID(0)
            var size = UInt32(MemoryLayout<AudioDeviceID>.size)
            return AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &id) == noErr ? id : nil
        }
        set {
            guard var id = newValue else { return }
            var addr = address(kAudioHardwarePropertyDefaultInputDevice)
            AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, UInt32(MemoryLayout<AudioDeviceID>.size), &id)
        }
    }
}

/// Plays the phone's microphone into BlackHole, and makes BlackHole the default input while it runs.
final class PhoneMic {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16000, channels: 1, interleaved: false)!
    private(set) var running = false
    // shortcut: a device number is valid until the Mac restarts; store the device UID if a crash plus a restart ever leaves BlackHole selected.
    private var previousInput: AudioDeviceID? {
        get { (UserDefaults.standard.object(forKey: "previousInput") as? Int).map { AudioDeviceID($0) } }
        set { UserDefaults.standard.set(newValue.map { Int($0) }, forKey: "previousInput") }
    }

    /// After a crash while talk was active, the input is still BlackHole. Put the saved one back.
    func recoverInput() {
        if let previousInput, AudioDevices.defaultInput == AudioDevices.blackHole { AudioDevices.defaultInput = previousInput }
        previousInput = nil
    }

    init() {
        // A change of an audio device (this class changes the default input) makes the engine stop and forget its output device.
        // Without this, the engine can start again on the Mac speakers.
        NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            guard let self, self.running else { return }
            if !self.openOutput() { Log.add("phone microphone: output is not BlackHole after an audio change, stopped"); self.stop() }
        }
    }

    /// False when BlackHole is not loaded.
    func start() -> Bool {
        guard !running else { return true }
        guard let device = AudioDevices.blackHole else { return false }
        // Input first: the change makes the engine configure again, and that must happen before it starts.
        if AudioDevices.defaultInput != device { previousInput = AudioDevices.defaultInput }
        AudioDevices.defaultInput = device
        running = true
        if !openOutput() { stop(); return false }
        return true
    }

    /// Sends the engine output to BlackHole and starts it. False if the output is any other device: then nothing plays.
    private func openOutput() -> Bool {
        guard let device = AudioDevices.blackHole, let unit = engine.outputNode.audioUnit else { return false }
        engine.stop()
        if player.engine == nil { engine.attach(player) }
        engine.connect(player, to: engine.mainMixerNode, format: format)
        _ = select(device, on: unit)
        do { try engine.start() } catch {
            Log.add("phone microphone: engine did not start: \(error.localizedDescription)")
            return false
        }
        // The change of the default input makes the engine go back to the default output (the speakers) when it starts.
        // So set the device again on the running engine, then check what it really uses: the phone voice must never come out of the Mac speakers.
        for _ in 0..<3 where current(of: unit) != device { _ = select(device, on: unit) }
        guard current(of: unit) == device, engine.isRunning else {
            Log.add("phone microphone: output stayed on \(AudioDevices.name(current(of: unit) ?? 0)), stopped")
            engine.stop()
            return false
        }
        player.play()
        Log.add("phone microphone: plays into \(AudioDevices.name(device))")
        return true
    }

    private func select(_ device: AudioDeviceID, on unit: AudioUnit) -> Bool {
        var device = device
        return AudioUnitSetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &device, UInt32(MemoryLayout<AudioDeviceID>.size)) == noErr
    }

    private func current(of unit: AudioUnit) -> AudioDeviceID? {
        var device = AudioDeviceID(0), size = UInt32(MemoryLayout<AudioDeviceID>.size)
        return AudioUnitGetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &device, &size) == noErr ? device : nil
    }

    func stop() {
        guard running else { return }
        running = false
        player.stop()
        engine.stop()
        recoverInput()
    }

    /// 16 kHz mono Int16 little-endian PCM from the phone.
    func play(_ pcm: Data) {
        let frames = pcm.count / 2
        guard running, frames > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)) else { return }
        buffer.frameLength = AVAudioFrameCount(frames)
        let out = buffer.floatChannelData![0]
        pcm.withUnsafeBytes { raw in
            for i in 0..<frames {
                let sample = Int16(littleEndian: raw.loadUnaligned(fromByteOffset: i * 2, as: Int16.self))
                out[i] = Float(sample) / 32768
            }
        }
        player.scheduleBuffer(buffer)
    }
}
