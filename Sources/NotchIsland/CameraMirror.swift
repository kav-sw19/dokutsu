import AVFoundation
import SwiftUI

/// The Mirror tab: a quick look at yourself before a call. The camera runs only while the tab is open.
final class CameraMirror: ObservableObject {
    enum Status: Equatable { case idle, starting, running, denied, noCamera }

    @Published private(set) var status: Status = .idle
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "notchisland.mirror")
    private var configured = false
    private var wanted = false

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
        queue.async { if self.session.isRunning { self.session.stopRunning() } }
        if status == .running || status == .starting { status = .idle }
    }

    private func run() {
        guard wanted else { return }
        status = .starting
        queue.async {
            if !self.configured {
                self.session.beginConfiguration()
                self.session.sessionPreset = .high
                let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
                    ?? AVCaptureDevice.default(for: .video)
                guard let device, let input = try? AVCaptureDeviceInput(device: device), self.session.canAddInput(input) else {
                    self.session.commitConfiguration()
                    DispatchQueue.main.async { self.status = .noCamera }
                    return
                }
                self.session.addInput(input)
                self.session.commitConfiguration()
                self.configured = true
            }
            guard self.wanted else { return }
            self.session.startRunning()
            DispatchQueue.main.async { self.status = self.session.isRunning ? .running : .noCamera }
        }
    }

    static func openPrivacySettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera")!)
    }
}

/// The live picture, mirrored like a real mirror.
struct CameraPreview: NSViewRepresentable {
    let session: AVCaptureSession

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        if let connection = layer.connection, connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = true
        }
        view.layer = layer
        view.wantsLayer = true
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        // The connection exists only once the session has an input; mirror it when it appears.
        if let connection = (view.layer as? AVCaptureVideoPreviewLayer)?.connection,
           connection.isVideoMirroringSupported, !connection.isVideoMirrored {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = true
        }
    }
}

struct MirrorTab: View {
    @Environment(\.islandStyle) private var style
    @ObservedObject var mirror: CameraMirror

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous).fill(style.surface)
            switch mirror.status {
            case .running, .starting:
                CameraPreview(session: mirror.session)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .opacity(mirror.status == .running ? 1 : 0)
                    .animation(.easeOut(duration: 0.25), value: mirror.status)
                if mirror.status == .starting { Spinner(color: style.accent).frame(width: 16, height: 16) }
            case .denied:
                message("Camera access is off", button: "Open Privacy Settings") { CameraMirror.openPrivacySettings() }
            case .noCamera:
                message("No camera found", button: nil) {}
            case .idle:
                EmptyView()
            }
        }
        .frame(height: 150)
        .onAppear { mirror.start() }
        .onDisappear { mirror.stop() }
    }

    private func message(_ text: String, button: String?, action: @escaping () -> Void) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "video.slash.fill").font(.system(size: 20)).foregroundStyle(style.tertiary)
            Text(text).font(.system(size: 12, weight: .medium)).foregroundStyle(style.secondary)
            if let button {
                Button(button, action: action).buttonStyle(.plain).font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(style.accent)
            }
        }
    }
}
