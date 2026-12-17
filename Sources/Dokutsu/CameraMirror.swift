import AVFoundation
import SwiftUI

/// The Mirror tab: a quick look at yourself before a call. The camera runs only while the tab is open.
///
/// AVCaptureSession throws (and the app dies) if it is started while it is being reconfigured, and adding a
/// preview layer reconfigures it. So there is one preview layer for the app's lifetime, attached on the session
/// queue, and every session change (configure, start, stop) happens on that one serial queue.
final class CameraMirror: ObservableObject {
    enum Status: Equatable { case idle, starting, running, denied, noCamera }

    @Published private(set) var status: Status = .idle
    let session = AVCaptureSession()
    /// Shared by every Mirror view; moved between them rather than recreated.
    let previewLayer: AVCaptureVideoPreviewLayer
    private let queue = DispatchQueue(label: "dokutsu.mirror")
    // Touched only on `queue`.
    private var configured = false
    private var wantRunning = false
    // Touched only on the main thread.
    private var wanted = false

    init() {
        previewLayer = AVCaptureVideoPreviewLayer(sessionWithNoConnection: session)
        previewLayer.videoGravity = .resizeAspectFill
    }

    func start() {
        wanted = true
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: run()
        case .notDetermined:
            status = .starting
            AVCaptureDevice.requestAccess(for: .video) { ok in
                DispatchQueue.main.async { ok ? self.run() : (self.status = .denied) }
            }
        default: status = .denied
        }
    }

    func stop() {
        wanted = false
        queue.async {
            self.wantRunning = false
            if self.session.isRunning { self.session.stopRunning() }
        }
        if status == .running || status == .starting { status = .idle }
    }

    private func run() {
        guard wanted else { return }
        status = .starting
        queue.async {
            self.wantRunning = true
            if !self.configured {
                guard self.configure() else {
                    DispatchQueue.main.async { self.status = .noCamera }
                    return
                }
                self.configured = true
            }
            // A stop may have been queued after this start: honour the latest request.
            guard self.wantRunning else { return }
            if !self.session.isRunning { self.session.startRunning() }
            let running = self.session.isRunning
            DispatchQueue.main.async {
                guard self.wanted else { return }
                self.status = running ? .running : .noCamera
            }
        }
    }

    /// On `queue`: the camera input and the preview layer's connection, in one configuration pass.
    private func configure() -> Bool {
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .high
        let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
            ?? AVCaptureDevice.default(for: .video)
        guard let device, let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) else { return false }
        session.addInputWithNoConnections(input)
        guard let port = input.ports.first(where: { $0.mediaType == .video }) else { return false }
        let connection = AVCaptureConnection(inputPort: port, videoPreviewLayer: previewLayer)
        guard session.canAddConnection(connection) else { return false }
        session.addConnection(connection)
        // Mirrored like a real mirror.
        if connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = true
        }
        return true
    }

    static func openPrivacySettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera")!)
    }
}

/// Hosts the mirror's shared preview layer. Never touches the session itself.
struct CameraPreview: NSViewRepresentable {
    let layer: AVCaptureVideoPreviewLayer

    final class Host: NSView {
        let preview: AVCaptureVideoPreviewLayer
        init(preview: AVCaptureVideoPreviewLayer) {
            self.preview = preview
            super.init(frame: .zero)
            wantsLayer = true
        }
        required init?(coder: NSCoder) { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            // Adding a layer elsewhere removes it from its old parent, so the newest view takes it.
            if window != nil, preview.superlayer !== layer { layer?.addSublayer(preview); needsLayout = true }
        }

        override func layout() {
            super.layout()
            guard preview.superlayer === layer else { return }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            preview.frame = bounds
            CATransaction.commit()
        }
    }

    func makeNSView(context: Context) -> Host { Host(preview: layer) }
    func updateNSView(_ view: Host, context: Context) { view.needsLayout = true }

    static func dismantleNSView(_ view: Host, coordinator: ()) {
        // Only let go if a newer Mirror view hasn't already taken the layer.
        if view.preview.superlayer === view.layer { view.preview.removeFromSuperlayer() }
    }
}

struct MirrorTab: View {
    @Environment(\.islandStyle) private var style
    @ObservedObject var mirror: CameraMirror

    static let height: CGFloat = 150

    var body: some View {
        ZStack {
            GlassSurface(shape: RoundedRectangle(cornerRadius: IslandMetrics.rowRadius, style: .continuous))
            switch mirror.status {
            case .running, .starting:
                CameraPreview(layer: mirror.previewLayer)
                    .clipShape(RoundedRectangle(cornerRadius: IslandMetrics.rowRadius, style: .continuous))
                    .opacity(mirror.status == .running ? 1 : 0)
                    .animation(.easeOut(duration: 0.25), value: mirror.status)
                if mirror.status == .starting { Spinner(color: style.accent).frame(width: 16, height: 16) }
            case .denied:
                IslandEmptyState(symbol: "video.slash", title: "Camera access is off", actionTitle: "Open Privacy Settings") {
                    CameraMirror.openPrivacySettings()
                }
            case .noCamera:
                IslandEmptyState(symbol: "video.slash", title: "No camera found")
            case .idle:
                // Between closing and the next start: the same spinner as while starting, not an empty box.
                Spinner(color: style.accent).frame(width: 16, height: 16)
            }
        }
        .frame(height: Self.height)
        .onAppear { mirror.start() }
        .onDisappear { mirror.stop() }
    }
}
