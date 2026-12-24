import CoreMotion
import SwiftUI
import WingdeeKit

/// Watches the motion of the phone for the send gesture: push the phone away and stop it suddenly.
final class SendGesture {
    private let motion = CMMotionManager()
    private var detector = PushDetector(profile: .standard)
    private var stopWork: DispatchWorkItem?

    static var profile: PushProfile {
        get { UserDefaults.standard.string(forKey: "pushProfile").flatMap(PushProfile.init(text:)) ?? .standard }
        set { UserDefaults.standard.set(newValue.text, forKey: "pushProfile") }
    }

    /// Looks for the gesture with the person's own profile, until `stop()` or for `seconds` (0: no limit). Each found gesture goes to `found`.
    func watch(for seconds: Double, found: @escaping () -> Void) {
        // The setting goes from 0 (strict) to 1 (easy).
        let easy = UserDefaults.standard.object(forKey: "pushSensitivity") as? Double ?? 0.5
        run(PushDetector(profile: Self.profile, strictness: 0.9 - easy * 0.5)) { _ in found() }
        guard seconds > 0 else { return }
        let work = DispatchWorkItem { [weak self] in self?.stop() }
        stopWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    /// Finds any push with a stop, until `stop()`. For the screen where the person teaches the gesture.
    func record(found: @escaping (PushEvent) -> Void) { run(PushDetector(profile: .loose), found: found) }

    func stop() {
        stopWork?.cancel()
        motion.stopDeviceMotionUpdates()
    }

    private func run(_ detector: PushDetector, found: @escaping (PushEvent) -> Void) {
        stop()
        guard motion.isDeviceMotionAvailable else { return }
        self.detector = detector
        motion.deviceMotionUpdateInterval = 1.0 / 100
        motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
            guard let self, let a = data?.userAcceleration, let time = data?.timestamp else { return }
            if let event = self.detector.feed(x: a.x, y: a.y, z: a.z, time: time) { found(event) }
        }
    }
}

/// Covers the screen after the gesture. Enter goes to the Mac when the time is over, if no tap came first.
struct SendCountdown: View {
    static let seconds = 2.0
    let cancel: () -> Void
    @State private var left = 1.0
    @State private var number = Int(SendCountdown.seconds)

    var body: some View {
        // A button, and all of the screen: no need to look or aim.
        Button(action: cancel) {
            VStack(spacing: 18) {
                ZStack {
                    Circle().stroke(Theme.line, lineWidth: 10)
                    Circle().trim(from: 0, to: left).stroke(Theme.talk, style: StrokeStyle(lineWidth: 10, lineCap: .round)).rotationEffect(.degrees(-90))
                    Text("\(number)").font(.system(size: 72, weight: .bold, design: .rounded)).monospacedDigit().contentTransition(.numericText())
                }
                .frame(width: 180, height: 180)
                Text("Enter goes to the Mac").font(.title3.weight(.semibold))
                Text("Tap anywhere to cancel").font(.headline).foregroundStyle(Theme.talk)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.ground.opacity(0.96))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.text)
        .ignoresSafeArea()
        .accessibilityLabel("Cancel Enter")
        .task {
            withAnimation(.linear(duration: Self.seconds)) { left = 0 }
            // One tap in the hand for each second that is left.
            while number > 1 {
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
                withAnimation { number -= 1 }
                Haptic.count()
            }
        }
    }
}

/// Settings page: the person does the gesture a few times, and the app keeps how strong and how fast it is.
struct GestureTeachView: View {
    private static let wanted = 6
    @State private var samples: [PushEvent] = []
    @State private var saved = false
    @State private var gesture = SendGesture()

    var body: some View {
        List {
            Section {
                Text("Hold the iPhone as you do when you talk. Push it away from you and stop it suddenly, like a short knock in the air. Do it \(Self.wanted) times, with a pause between. Hold it the same way each time: the app also learns the direction.")
            }
            Section {
                LabeledContent(saved ? "Saved" : "Gestures found", value: "\(samples.count) of \(Self.wanted)")
                ForEach(Array(samples.enumerated()), id: \.offset) { index, sample in
                    LabeledContent("\(index + 1)", value: String(format: "push %.1f g · stop %.1f g · %.2f s · %@", sample.push, sample.brake, sample.gap, way(sample.direction)))
                        .font(.footnote).monospacedDigit()
                }
            } footer: {
                Text(saved
                    ? "The app now looks for a move like the middle one of these, in the same direction. A move the other way, such as a pull to your body, does nothing. If it finds the gesture too often or too seldom, change Sensitivity in Settings."
                    : "Each gesture that is found gives a tap in your hand. A soft move is not found: make the stop sharp.")
            }
            if !samples.isEmpty {
                Section { Button("Start again") { samples = []; saved = false; listen() } }
            }
        }
        .navigationTitle("Teach the gesture")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: listen)
        .onDisappear { gesture.stop() }
    }

    /// The main axis of a push, in plain words.
    private func way(_ direction: [Double]) -> String {
        let axis = direction.indices.max { abs(direction[$0]) < abs(direction[$1]) } ?? 2
        let names = [["left", "right"], ["down", "up"], ["back", "front"]]
        return names[axis][direction[axis] > 0 ? 1 : 0]
    }

    private func listen() {
        gesture.record { event in
            guard samples.count < Self.wanted else { return }
            samples.append(event)
            Haptic.firm()
            guard samples.count == Self.wanted, let profile = PushProfile(samples: samples) else { return }
            SendGesture.profile = profile
            saved = true
            gesture.stop()
            Haptic.success()
        }
    }
}
