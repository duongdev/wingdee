import SwiftUI
import WingdeeKit

/// One switch for each optional feature. A feature that is off is not on the remote.
struct FeaturesView: View {
    /// The switches are in UserDefaults. This makes the list draw again after a change.
    @State private var changes = 0
    private let store = UserDefaults.standard

    var body: some View {
        let _ = changes
        Form {
            ForEach(Features.all) { feature in
                let parent = Features.feature(feature.needs)
                let usable = parent.map { Features.isOn($0) } ?? true
                Section {
                    Toggle(feature.name, isOn: Binding(
                        get: { Features.isSet(feature) },
                        set: { store.set($0, forKey: feature.id); changes += 1; Haptic.tick() }
                    ))
                    .disabled(!usable)
                } footer: {
                    Text(usable ? feature.about : "\(feature.about) Turn on \(parent?.name ?? "") first.")
                }
            }
        }
        .navigationTitle("Features")
        .navigationBarTitleDisplayMode(.inline)
    }
}
