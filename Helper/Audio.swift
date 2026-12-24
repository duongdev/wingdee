import AudioToolbox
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

    static func uid(_ id: AudioDeviceID) -> String? {
        var addr = address(kAudioDevicePropertyDeviceUID)
        var uid: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &uid) == noErr else { return nil }
        return uid?.takeRetainedValue() as String?
    }

    static func hasInput(_ id: AudioDeviceID) -> Bool {
        var addr = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreams, mScope: kAudioDevicePropertyScopeInput, mElement: kAudioObjectPropertyElementMain)
        var size = UInt32(0)
        return AudioObjectGetPropertyDataSize(id, &addr, 0, nil, &size) == noErr && size > 0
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
    // An audio queue and not AVAudioEngine: the engine follows the default output. When the default input changed (this class changes it),
    // the engine went back to the Mac speakers a moment after it started, and the phone voice came out of them.
    // A queue stays on the one device it was given, or it does not play.
    private var queue: AudioQueueRef?
    // For the log: how well the audio of this talk arrived. A gap is heard as a cut in the voice.
    private var packets = 0, gaps = 0, longestGap = 0.0, lastPacket = 0.0
    var running: Bool { queue != nil }
    // shortcut: a device number is valid until the Mac restarts; store the device UID if a crash plus a restart ever leaves BlackHole selected.
    private var previousInput: AudioDeviceID? {
        get { (UserDefaults.standard.object(forKey: "previousInput") as? Int).map { AudioDeviceID($0) } }
        set { UserDefaults.standard.set(newValue.map { Int($0) }, forKey: "previousInput") }
    }

    /// After a crash while talk was active, the input is still BlackHole. Put the saved one back.
    func recoverInput() {
        if let previousInput, AudioDevices.defaultInput == AudioDevices.blackHole {
            AudioDevices.defaultInput = previousInput
            // The old input is gone, for example AirPods that disconnected during the talk. Do not leave the Mac on a silent microphone.
            if AudioDevices.defaultInput == AudioDevices.blackHole, let other = AudioDevices.all.first(where: { $0 != AudioDevices.blackHole && AudioDevices.hasInput($0) }) {
                AudioDevices.defaultInput = other
                Log.add("phone microphone: the old input is gone, input is now \(AudioDevices.name(other))")
            }
        }
        previousInput = nil
    }

    /// False when BlackHole is not loaded or does not take the audio.
    func start() -> Bool {
        guard !running else { return true }
        guard let device = AudioDevices.blackHole, let uid = AudioDevices.uid(device) else { return false }
        // What the phone sends: 16 kHz mono Int16. The queue converts it for the device.
        var format = AudioStreamBasicDescription(
            mSampleRate: 16000, mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked,
            mBytesPerPacket: 2, mFramesPerPacket: 1, mBytesPerFrame: 2, mChannelsPerFrame: 1, mBitsPerChannel: 16, mReserved: 0)
        var made: AudioQueueRef?
        // Each buffer is used one time, then freed.
        guard AudioQueueNewOutput(&format, { _, queue, buffer in AudioQueueFreeBuffer(queue, buffer) }, nil, nil, nil, 0, &made) == noErr, let made else { return false }
        var name = uid as CFString
        let bound = AudioQueueSetProperty(made, kAudioQueueProperty_CurrentDevice, &name, UInt32(MemoryLayout<CFString>.size))
        guard bound == noErr, AudioQueueStart(made, nil) == noErr else {
            Log.add("phone microphone: BlackHole did not take the audio (\(bound))")
            AudioQueueDispose(made, true)
            return false
        }
        queue = made
        packets = 0; gaps = 0; longestGap = 0; lastPacket = 0
        if AudioDevices.defaultInput != device { previousInput = AudioDevices.defaultInput }
        AudioDevices.defaultInput = device
        Log.add("phone microphone: plays into \(AudioDevices.name(device))")
        return true
    }

    func stop() {
        guard let queue else { return }
        self.queue = nil
        AudioQueueDispose(queue, true)
        Log.add("phone microphone: \(packets) packets, \(gaps) gaps over 150 ms, longest \(Int(longestGap * 1000)) ms")
        recoverInput()
    }

    /// 16 kHz mono Int16 little-endian PCM from the phone.
    func play(_ pcm: Data) {
        let bytes = pcm.count & ~1
        let now = ProcessInfo.processInfo.systemUptime
        if lastPacket > 0 {
            // The phone sends a packet about each 40 ms.
            if now - lastPacket > 0.15 { gaps += 1 }
            longestGap = max(longestGap, now - lastPacket)
        }
        lastPacket = now
        packets += 1
        var buffer: AudioQueueBufferRef?
        guard let queue, bytes > 0, AudioQueueAllocateBuffer(queue, UInt32(bytes), &buffer) == noErr, let buffer else { return }
        pcm.copyBytes(to: buffer.pointee.mAudioData.assumingMemoryBound(to: UInt8.self), count: bytes)
        buffer.pointee.mAudioDataByteSize = UInt32(bytes)
        if AudioQueueEnqueueBuffer(queue, buffer, 0, nil) != noErr { AudioQueueFreeBuffer(queue, buffer) }
    }
}
