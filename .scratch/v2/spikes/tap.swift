import AppKit
import CoreAudio

let log = FileHandle(forWritingAtPath: CommandLine.arguments[1])!
func say(_ text: String) { log.seekToEndOfFile(); log.write((text + "\n").data(using: .utf8)!) }

let tap = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
tap.uuid = UUID()
tap.muteBehavior = .mutedWhenTapped
tap.isPrivate = true
var tapID = AudioObjectID(kAudioObjectUnknown)
say("create tap \(AudioHardwareCreateProcessTap(tap, &tapID)) id \(tapID)")
let description: [String: Any] = [
    kAudioAggregateDeviceNameKey: "wingdee-tap", kAudioAggregateDeviceUIDKey: UUID().uuidString,
    kAudioAggregateDeviceIsPrivateKey: true, kAudioAggregateDeviceTapAutoStartKey: true,
    kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: tap.uuid.uuidString]],
]
var device = AudioObjectID(kAudioObjectUnknown)
say("create device \(AudioHardwareCreateAggregateDevice(description as CFDictionary, &device)) id \(device)")
nonisolated(unsafe) var peak: Float = 0
nonisolated(unsafe) var frames = 0
var proc: AudioDeviceIOProcID?
let made = AudioDeviceCreateIOProcIDWithBlock(&proc, device, nil) { _, input, _, _, _ in
    for buffer in UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input)) {
        guard let data = buffer.mData else { continue }
        let samples = UnsafeBufferPointer(start: data.assumingMemoryBound(to: Float.self), count: Int(buffer.mDataByteSize) / 4)
        frames += samples.count
        for sample in samples where abs(sample) > peak { peak = abs(sample) }
    }
}
say("io proc \(made)")
say("start \(AudioDeviceStart(device, proc))")
for second in 0..<40 {
    let play = Process(); play.executableURL = URL(fileURLWithPath: "/usr/bin/afplay"); play.arguments = ["/System/Library/Sounds/Glass.aiff"]
    try? play.run()
    Thread.sleep(forTimeInterval: 2)
    say("t \(second * 2)s samples \(frames) peak \(peak)")
    if peak > 0.01 { break }
}
AudioDeviceStop(device, proc)
AudioHardwareDestroyAggregateDevice(device)
AudioHardwareDestroyProcessTap(tapID)
say("end")
