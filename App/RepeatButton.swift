import SwiftUI

/// A key that repeats while it is held, like a key on a Mac keyboard: once at touch, then again and again after a short wait.
struct RepeatButton<Label: View>: View {
    /// `isRepeat` is false for the first press of a touch.
    let action: (_ isRepeat: Bool) -> Void
    @ViewBuilder let label: () -> Label
    // Goes back to false when the touch ends and also when the system cancels it.
    @GestureState private var down = false
    @State private var repeating: Task<Void, Never>?

    var body: some View {
        label()
            .opacity(down ? 0.6 : 1)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).updating($down) { _, down, _ in down = true })
            .onChange(of: down) { _, down in
                repeating?.cancel()
                guard down else { return }
                action(false)
                Haptic.tap()
                repeating = Task { @MainActor in
                    // The Mac defaults are near these: wait 0.4 s, then 14 times a second.
                    try? await Task.sleep(for: .milliseconds(400))
                    while !Task.isCancelled {
                        action(true)
                        Haptic.tick()
                        try? await Task.sleep(for: .milliseconds(70))
                    }
                }
            }
            .onDisappear { repeating?.cancel() }
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { action(false) }
    }
}
