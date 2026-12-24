import CoreAudio
import Foundation
import WingdeeKit

/// The sound of the Mac, for the phone. A process tap takes what every other program plays, and the speakers are silent while it runs.
/// The first start shows the permission prompt for audio capture.
final class SoundTap {
    private var tap = AudioObjectID(kAudioObjectUnknown)
    private var device = AudioObjectID(kAudioObjectUnknown)
    private var proc: AudioDeviceIOProcID?

    // The first start waits for the answer to the permission prompt, for as long as it takes. Never on the main queue: that hangs the helper in a session.
    private let queue = DispatchQueue(label: "dev.duong.wingdee.sound")

    /// `send` runs on the audio thread with one sound packet.
    func start(send: @escaping @Sendable (Data) -> Void) { queue.async { self.begin(send) } }
    func stop() { queue.async { self.end() } }

    /// Shows the permission prompt at a time when no session runs.
    func ask() {
        queue.async {
            guard self.proc == nil else { return }
            self.begin { _ in }
            self.end()
        }
    }

    private func begin(_ send: @escaping @Sendable (Data) -> Void) {
        guard proc == nil else { return }
        // Not the helper: it plays the voice of the phone into the virtual microphone, and the phone must not get that back.
        let description = CATapDescription(stereoGlobalTapButExcludeProcesses: Self.ownProcess().map { [$0] } ?? [])
        description.uuid = UUID()
        description.muteBehavior = .mutedWhenTapped
        description.isPrivate = true
        guard AudioHardwareCreateProcessTap(description, &tap) == noErr else { Log.add("sound: no tap"); return }
        var format = AudioStreamBasicDescription()
        var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        var address = AudioObjectPropertyAddress(mSelector: kAudioTapPropertyFormat, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(tap, &address, 0, nil, &size, &format) == noErr, format.mFormatFlags & kAudioFormatFlagIsFloat != 0, format.mBitsPerChannel == 32 else {
            Log.add("sound: the tap format is not 32-bit float")
            end()
            return
        }
        let aggregate: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Wingdee sound", kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceIsPrivateKey: true, kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: description.uuid.uuidString]],
        ]
        guard AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &device) == noErr else { Log.add("sound: no device"); end(); return }
        let rate = UInt32(format.mSampleRate)
        guard let codec = SoundEncoder(rate: format.mSampleRate) else { Log.add("sound: no encoder"); end(); return }
        nonisolated(unsafe) let encoder = codec
        nonisolated(unsafe) var quiet = 0
        let made = AudioDeviceCreateIOProcIDWithBlock(&proc, device, nil) { _, input, _, _, _ in
            let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
            guard let first = buffers.first, let left = first.mData?.assumingMemoryBound(to: Float.self) else { return }
            // Two buffers of one channel, or one buffer with the channels in turn.
            let split = buffers.count >= 2 && first.mNumberChannels == 1
            let right = split ? buffers[1].mData?.assumingMemoryBound(to: Float.self) : nil
            let channels = split ? 1 : max(Int(first.mNumberChannels), 1)
            let frames = Int(first.mDataByteSize) / 4 / channels
            var peak: Float = 0
            let packets = encoder.encode(frames: frames) { outLeft, outRight in
                for frame in 0..<frames {
                    let l = left[frame * channels]
                    let r = split ? (right?[frame] ?? l) : channels > 1 ? left[frame * channels + 1] : l
                    peak = max(peak, abs(l), abs(r))
                    outLeft[frame] = l
                    outRight[frame] = r
                }
            }
            // Silence is not sent, after a short tail so the end of a sound is not cut.
            quiet = peak < 0.0005 ? quiet + 1 : 0
            guard quiet < 20 else { return }
            for packet in packets { send(SoundPacket.packet(rate: rate, data: packet)) }
        }
        guard made == noErr, AudioDeviceStart(device, proc) == noErr else { Log.add("sound: no start"); end(); return }
        Log.add("sound on, \(rate) Hz")
    }

    private func end() {
        if let proc { AudioDeviceStop(device, proc); AudioDeviceDestroyIOProcID(device, proc); Log.add("sound off") }
        proc = nil
        if device != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(device); device = AudioObjectID(kAudioObjectUnknown) }
        if tap != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tap); tap = AudioObjectID(kAudioObjectUnknown) }
    }

    private static func ownProcess() -> AudioObjectID? {
        var pid = getpid()
        var object = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyTranslatePIDToProcessObject, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, UInt32(MemoryLayout<pid_t>.size), &pid, &size, &object)
        return status == noErr && object != kAudioObjectUnknown ? object : nil
    }
}
