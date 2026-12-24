import AVFoundation
import Network
import SwiftUI
import WingdeeKit

/// Receives the picture of the Mac screen and shows it. The system decodes in the display layer.
final class ScreenStream: ObservableObject {
    /// Width divided by height of the Mac screen. Nil until the first key frame.
    @Published var aspect: CGFloat?
    /// The Mac closed the stream: another phone took the screen, or remote desktop went off.
    @Published var closed = false
    let layer = AVSampleBufferDisplayLayer()
    let sound = SoundPlayer()
    private var connection: NWConnection?
    private var reader = VideoFrameReader()
    private var format: CMVideoFormatDescription?
    private var frames = 0

    init() { layer.videoGravity = .resizeAspect }

    func start(host: NWEndpoint.Host, port: UInt16, key: Data) {
        stop()
        closed = false
        guard let port = NWEndpoint.Port(rawValue: port) else { return }
        let connection = NWConnection(host: host, port: port, using: Secure.parameters(key: key, udp: false))
        connection.stateUpdateHandler = { [weak self, weak connection] state in
            switch state {
            case .ready: Log.add("screen connected")
            case .failed, .waiting:
                Log.add("screen connection: \(state)")
                // The remote view starts it again when the Mac says hello again.
                if let self, self.connection === connection { self.stop(); self.closed = true }
            default: break
            }
        }
        self.connection = connection
        connection.start(queue: .main)
        receive(connection)
    }

    func stop() {
        connection?.cancel(); connection = nil
        sound.stop()
        reader = VideoFrameReader()
        format = nil
        aspect = nil
        layer.sampleBufferRenderer.flush(removingDisplayedImage: true)
    }

    var running: Bool { connection != nil }

    private func receive(_ connection: NWConnection) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { [weak self, weak connection] data, _, isComplete, error in
            guard let self, let connection, self.connection === connection else { return }
            if let data {
                guard let frames = self.reader.push(data) else { self.stop(); return }
                frames.forEach(self.show)
                self.reader.sound.forEach(self.sound.play)
            }
            if isComplete || error != nil { self.stop(); self.closed = true } else { self.receive(connection) }
        }
    }

    private func show(_ frame: VideoFrame) {
        if frame.key, let made = Self.format(frame.parameterSets) {
            format = made
            let size = CMVideoFormatDescriptionGetDimensions(made)
            if size.height > 0 { aspect = CGFloat(size.width) / CGFloat(size.height) }
            Log.add("screen picture \(size.width) x \(size.height)")
        }
        let renderer = layer.sampleBufferRenderer
        if renderer.status == .failed {
            // A frame that does not decode breaks all frames after it. Start again at the next key frame.
            Log.add("screen decode failed")
            renderer.flush()
            guard frame.key else { return }
        }
        guard let format, let sample = Self.sample(frame.data, format: format) else { return }
        renderer.enqueue(sample)
        frames += 1
        // The two clocks agree only when both are set by the network, so this is a rough number.
        if frames % 300 == 1 { Log.add("screen delay \(Int((Date().timeIntervalSince1970 - frame.capturedAt) * 1000)) ms") }
    }

    private static func format(_ sets: [Data]) -> CMVideoFormatDescription? {
        guard sets.count >= 3 else { return nil }
        // The pointers must stay valid for the call, so each set gets its own copy.
        let copies = sets.map { set -> UnsafeMutablePointer<UInt8> in
            let pointer = UnsafeMutablePointer<UInt8>.allocate(capacity: max(set.count, 1))
            set.copyBytes(to: pointer, count: set.count)
            return pointer
        }
        defer { copies.forEach { $0.deallocate() } }
        var format: CMVideoFormatDescription?
        CMVideoFormatDescriptionCreateFromHEVCParameterSets(
            allocator: nil, parameterSetCount: sets.count, parameterSetPointers: copies.map { UnsafePointer($0) }, parameterSetSizes: sets.map(\.count),
            nalUnitHeaderLength: 4, extensions: nil, formatDescriptionOut: &format)
        return format
    }

    private static func sample(_ data: Data, format: CMVideoFormatDescription) -> CMSampleBuffer? {
        var block: CMBlockBuffer?
        guard CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: data.count, blockAllocator: nil, customBlockSource: nil,
                                                 offsetToData: 0, dataLength: data.count, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block) == noErr, let block,
              data.withUnsafeBytes({ CMBlockBufferReplaceDataBytes(with: $0.baseAddress!, blockBuffer: block, offsetIntoDestination: 0, dataLength: data.count) }) == noErr else { return nil }
        var sample: CMSampleBuffer?
        var size = data.count
        guard CMSampleBufferCreateReady(allocator: nil, dataBuffer: block, formatDescription: format, sampleCount: 1, sampleTimingEntryCount: 0, sampleTimingArray: nil,
                                        sampleSizeEntryCount: 1, sampleSizeArray: &size, sampleBufferOut: &sample) == noErr, let sample else { return nil }
        // No clock: show each frame as soon as it is decoded.
        if let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: true), CFArrayGetCount(attachments) > 0 {
            let first = unsafeBitCast(CFArrayGetValueAtIndex(attachments, 0), to: CFMutableDictionary.self)
            CFDictionarySetValue(first, Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(), Unmanaged.passUnretained(kCFBooleanTrue).toOpaque())
        }
        return sample
    }
}

/// The picture of the Mac screen. A pinch zooms it on the phone, one finger moves it when it is zoomed, and a double tap zooms to the place of the tap and back.
/// This zoom changes nothing on the Mac.
struct ScreenView: UIViewRepresentable {
    let stream: ScreenStream

    func makeUIView(context: Context) -> ZoomView {
        let view = ZoomView()
        view.content.layer.addSublayer(stream.layer)
        view.content.video = stream.layer
        view.isAccessibilityElement = true
        view.accessibilityLabel = "Mac screen"
        view.accessibilityHint = "Double tap with one finger to zoom"
        return view
    }

    func updateUIView(_ view: ZoomView, context: Context) {}

    final class ZoomView: UIScrollView, UIScrollViewDelegate {
        let content = LayerView()
        private var laidOut = CGSize.zero
        /// A double tap zooms to this. Text of the Mac at the default size is easy to read at it.
        private let tapZoom: CGFloat = 2.5

        override init(frame: CGRect) {
            super.init(frame: frame)
            delegate = self
            maximumZoomScale = 5
            showsVerticalScrollIndicator = false
            showsHorizontalScrollIndicator = false
            contentInsetAdjustmentBehavior = .never
            addSubview(content)
            let tap = UITapGestureRecognizer(target: self, action: #selector(doubleTap))
            tap.numberOfTapsRequired = 2
            addGestureRecognizer(tap)
        }

        required init?(coder: NSCoder) { fatalError() }

        override func layoutSubviews() {
            super.layoutSubviews()
            // A new size (the phone turned or folded) starts without zoom.
            guard bounds.size != laidOut else { return }
            laidOut = bounds.size
            zoomScale = 1
            content.frame = CGRect(origin: .zero, size: bounds.size)
            contentSize = bounds.size
            contentOffset = .zero
        }

        func viewForZooming(in scrollView: UIScrollView) -> UIView? { content }

        @objc private func doubleTap(_ tap: UITapGestureRecognizer) {
            guard zoomScale < 1.05 else { setZoomScale(1, animated: true); return }
            let point = tap.location(in: content)
            let size = CGSize(width: bounds.width / tapZoom, height: bounds.height / tapZoom)
            zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2, width: size.width, height: size.height), animated: true)
        }
    }

    final class LayerView: UIView {
        var video: CALayer?
        override func layoutSubviews() {
            super.layoutSubviews()
            // No animation: the picture must follow a size change at once.
            CATransaction.begin(); CATransaction.setDisableActions(true)
            video?.frame = bounds
            CATransaction.commit()
        }
    }
}
