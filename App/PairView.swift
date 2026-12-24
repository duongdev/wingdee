import SwiftUI
import VisionKit
import WingdeeKit

struct PairView: View {
    @EnvironmentObject var remote: Remote
    @State private var pasted = ""
    @State private var failed = false

    private var canScan: Bool { DataScannerViewController.isSupported && DataScannerViewController.isAvailable }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Pair with your Mac").font(.system(size: 30, weight: .bold))
                Text("Open Wingdee Helper in the Mac menu bar. Select Settings, then Pair a phone. Scan the QR code it shows.")
                    .font(.system(size: 15)).foregroundStyle(Theme.muted)
                Group {
                    if canScan {
                        Scanner { text in pair(text) }
                    } else {
                        Text("The camera is not available. Paste the pairing link below.")
                            .font(.system(size: 14)).foregroundStyle(Theme.muted).multilineTextAlignment(.center).padding()
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .frame(maxWidth: 420).aspectRatio(1, contentMode: .fit)
                .background(Theme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(Theme.line))
                .frame(maxWidth: .infinity)

                VStack(alignment: .leading, spacing: 10) {
                    Text("Or paste the pairing link").font(.system(size: 13, weight: .semibold))
                    TextField("wingdee://pair…", text: $pasted)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .padding(.horizontal, 16).frame(height: 52)
                        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(failed ? Theme.talk : Theme.line))
                    if failed {
                        Text("This is not a Wingdee pairing link. Copy it again from the helper.")
                            .font(.system(size: 13)).foregroundStyle(Theme.talk)
                    }
                }
                Button { pair(pasted) } label: {
                    Text("Pair").font(.system(size: 16, weight: .bold)).frame(maxWidth: .infinity, minHeight: 56)
                        .foregroundStyle(Theme.onPoint)
                        .background(Theme.point, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                .disabled(pasted.isEmpty).opacity(pasted.isEmpty ? 0.5 : 1)
                Text("Your phone and Mac must be on the same Wi-Fi.")
                    .font(.system(size: 12)).foregroundStyle(Theme.muted).frame(maxWidth: .infinity)
            }
            .padding(24)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(Theme.text)
        .background(Theme.ground.ignoresSafeArea())
    }

    private func pair(_ text: String) {
        if let link = PairingLink(text) { remote.pair(link) } else { failed = true }
    }
}

private struct Scanner: UIViewControllerRepresentable {
    let found: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(found) }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.qr])], isHighlightingEnabled: true)
        scanner.delegate = context.coordinator
        try? scanner.startScanning()
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {}

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let found: (String) -> Void
        init(_ found: @escaping (String) -> Void) { self.found = found }

        func dataScanner(_ scanner: DataScannerViewController, didAdd items: [RecognizedItem], allItems: [RecognizedItem]) {
            for case let .barcode(code) in items { if let text = code.payloadStringValue { found(text) } }
        }
    }
}
