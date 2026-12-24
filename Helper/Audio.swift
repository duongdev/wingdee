import AVFoundation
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
    private var previousInput: AudioDeviceID?
    private(set) var running = false

    /// False when BlackHole is not loaded.
    @discardableResult
    func start() -> Bool {
        guard !running, var device = AudioDevices.blackHole, let unit = engine.outputNode.audioUnit else { return running }
        guard AudioUnitSetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &device, UInt32(MemoryLayout<AudioDeviceID>.size)) == noErr else { return false }
        if player.engine == nil {
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
        }
        do { try engine.start() } catch { return false }
        player.play()
        previousInput = AudioDevices.defaultInput
        AudioDevices.defaultInput = device
        running = true
        return true
    }

    func stop() {
        guard running else { return }
        running = false
        player.stop()
        engine.stop()
        // Do not leave the Mac on BlackHole: put the user's microphone back.
        if let previousInput, AudioDevices.defaultInput == AudioDevices.blackHole { AudioDevices.defaultInput = previousInput }
        previousInput = nil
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
