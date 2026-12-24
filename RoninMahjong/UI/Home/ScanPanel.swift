import AVFoundation
import SwiftUI
import UIKit

/// Join a room by scanning the QR code on a friend's screen.
struct ScanPanel: View {
    @Bindable var model: AppModel
    @State private var access = AVCaptureDevice.authorizationStatus(for: .video)
    /// A QR code that has nothing to do with this app is in view.
    @State private var wrong = false
    @State private var done = false
    @Environment(\.metrics) private var m
    @Environment(\.localizer) private var t

    var body: some View {
        PanelView(title: t("home.scan"), width: 560, height: 370, close: { model.panel = .join }) {
            switch access {
            case .authorized:
                if AVCaptureDevice.default(for: .video) != nil { finder } else { notice("home.cameraMissing") }
            case .notDetermined:
                Color.clear
            default:
                notice("home.cameraDenied", settings: true)
            }
        }
        .task {
            guard access == .notDetermined else { return }
            _ = await AVCaptureDevice.requestAccess(for: .video)
            access = AVCaptureDevice.authorizationStatus(for: .video)
        }
        .task(id: wrong) {
            guard wrong else { return }
            try? await Task.sleep(for: .seconds(2.5))
            if !Task.isCancelled { wrong = false }
        }
    }

    private var finder: some View {
        ZStack {
            CameraView(found: found)
            RoundedRectangle(cornerRadius: m(24), style: .continuous)
                .strokeBorder(.white, lineWidth: m(4))
                .shadow(color: .black.opacity(0.4), radius: m(4))
                .frame(width: m(200), height: m(200))
                .padding(.bottom, m(36))
            Text(t(wrong ? "home.scanWrong" : "home.scanHelp"))
                .font(.cute(m(13), .heavy))
                .multilineTextAlignment(.center)
                .padding(.horizontal, m(16))
                .padding(.vertical, m(6))
                .background(Capsule().fill(wrong ? Color.gold : Color.cream))
                .padding(m(12))
                .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .animation(.easeInOut(duration: 0.2), value: wrong)
    }

    /// Why there is no picture.
    private func notice(_ text: String, settings: Bool = false) -> some View {
        VStack(spacing: m(16)) {
            Image(systemName: "camera.fill").font(.system(size: m(44), weight: .semibold)).foregroundStyle(Color.plumSoft)
            Text(t(text))
                .font(.cute(m(15), .semibold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if settings {
                CandyButton(title: t("home.openSettings"), symbol: "gearshape.fill", candy: .sky, size: 15) {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
            }
        }
        .padding(m(24))
    }

    /// Called again and again while a code is in view, also while the panel closes.
    private func found(_ text: String) {
        guard !done else { return }
        guard let room = Invite.room(in: text) else {
            wrong = true
            return
        }
        done = true
        model.feedback.play(.tap, model.settings)
        model.join(room)
    }
}

/// What the back camera sees, reporting the QR codes in it.
private struct CameraView: UIViewRepresentable {
    var found: (String) -> Void

    func makeUIView(context: Context) -> CameraPreview { CameraPreview() }
    func updateUIView(_ view: CameraPreview, context: Context) { view.found = found }
    static func dismantleUIView(_ view: CameraPreview, coordinator: ()) { view.stop() }
}

private final class CameraPreview: UIView, AVCaptureMetadataOutputObjectsDelegate {
    var found: (String) -> Void = { _ in }

    private let session = AVCaptureSession()
    /// Starting and stopping blocks until the camera has done so.
    private let queue = DispatchQueue(label: "camera")
    private var rotation: AVCaptureDevice.RotationCoordinator?
    private var turned: NSKeyValueObservation?

    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    private var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }

    init() {
        super.init(frame: .zero)
        backgroundColor = .black
        preview.videoGravity = .resizeAspectFill
        preview.session = session
        let output = AVCaptureMetadataOutput()
        guard let camera = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: camera),
              session.canAddInput(input), session.canAddOutput(output) else { return }
        session.addInput(input)
        session.addOutput(output)
        output.setMetadataObjectsDelegate(self, queue: .main)
        output.metadataObjectTypes = [.qr]
        follow(camera)
        queue.async { [session] in session.startRunning() }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func stop() {
        found = { _ in }
        queue.async { [session] in session.stopRunning() }
    }

    /// Keep the picture upright in both landscape orientations.
    private func follow(_ camera: AVCaptureDevice) {
        let rotation = AVCaptureDevice.RotationCoordinator(device: camera, previewLayer: preview)
        self.rotation = rotation
        turned = rotation.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.initial, .new]) { [weak self] _, change in
            guard let angle = change.newValue else { return }
            Task { @MainActor [weak self] in self?.turn(to: angle) }
        }
    }

    private func turn(to angle: CGFloat) {
        guard let connection = preview.connection, connection.isVideoRotationAngleSupported(angle) else { return }
        connection.videoRotationAngle = angle
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject], from connection: AVCaptureConnection) {
        for case let code as AVMetadataMachineReadableCodeObject in objects {
            if let text = code.stringValue { found(text) }
        }
    }
}
