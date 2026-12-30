import AppKit
import AVFoundation
import CoreImage
import CoreMedia
import SwiftUI
import TotpCore

final class CameraScannerModel: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    @Published var status: String?
    let session = AVCaptureSession()
    var onCode: ((String) -> Void)?
    var onPermissionHandled: (() -> Void)?

    private let sessionQueue = DispatchQueue(label: "com.lawxen.totp.camera.session")
    private let frameQueue = DispatchQueue(label: "com.lawxen.totp.camera.frames")
    private var configured = false
    private var handled = false
    private var isStarted = false
    private var lastScanTime: CFTimeInterval = 0

    func start() {
        isStarted = true
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            onPermissionHandled?()
            configureAndStart()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    guard let self, self.isStarted else { return }
                    self.onPermissionHandled?()
                    if granted {
                        self.configureAndStart()
                    } else {
                        self.status = L10n.t("未获得摄像头权限，请在系统设置中允许 totp 使用摄像头。")
                    }
                }
            }
        case .denied, .restricted:
            status = L10n.t("未获得摄像头权限，请在系统设置中允许 totp 使用摄像头。")
            onPermissionHandled?()
        @unknown default:
            status = L10n.t("无法访问摄像头。")
            onPermissionHandled?()
        }
    }

    private func configureAndStart() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if !self.configured {
                self.session.beginConfiguration()
                self.session.sessionPreset = .high
                guard let device = AVCaptureDevice.default(for: .video),
                      let input = try? AVCaptureDeviceInput(device: device),
                      self.session.canAddInput(input) else {
                    self.session.commitConfiguration()
                    self.publishStatus(L10n.t("未检测到可用的摄像头。"))
                    return
                }
                self.session.addInput(input)

                let output = AVCaptureVideoDataOutput()
                output.alwaysDiscardsLateVideoFrames = true
                guard self.session.canAddOutput(output) else {
                    self.session.commitConfiguration()
                    self.publishStatus(L10n.t("无法启用摄像头图像捕获。"))
                    return
                }
                self.session.addOutput(output)
                output.setSampleBufferDelegate(self, queue: self.frameQueue)
                self.session.commitConfiguration()
                self.configured = true
            }
            if !self.session.isRunning {
                self.session.startRunning()
            }
        }
    }

    private func publishStatus(_ text: String) {
        DispatchQueue.main.async { [weak self] in
            self?.status = text
        }
    }

    func stop() {
        isStarted = false
        let session = self.session
        sessionQueue.async {
            if session.isRunning {
                session.stopRunning()
            }
        }
    }

    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard !handled else { return }
        let now = CACurrentMediaTime()
        guard now - lastScanTime >= 0.2 else { return }
        lastScanTime = now
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let image = CIImage(cvPixelBuffer: pixelBuffer)
        guard let value = ImageQRDecoder.decodeUpright(image: image), !value.isEmpty else {
            return
        }
        handled = true
        DispatchQueue.main.async { [weak self] in
            self?.onCode?(value)
        }
    }
}

struct CameraScannerView: View {
    var onScan: (String) -> Void
    var onCancel: () -> Void

    @StateObject private var model = CameraScannerModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L10n.t("摄像头扫码"))
                .font(.system(size: 17, weight: .semibold))
            Text(L10n.t("将二维码放入画面中，识别后会自动导入。"))
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

            CameraPreview(session: model.session)
                .frame(height: 300)
                .background(Color.black)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.12))
                )

            if let status = model.status {
                Text(status)
                    .font(.system(size: 11))
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Spacer()
                Button(L10n.t("关闭"), action: onCancel)
                    .keyboardShortcut(.cancelAction)
            }
        }
        .onAppear {
            setCameraWindowLevel(.floating)
            model.onCode = onScan
            model.onPermissionHandled = {
                bringManageWindowToFrontAfterSystemPrompt()
            }
            model.start()
        }
        .onDisappear {
            model.stop()
            setCameraWindowLevel(.normal)
        }
    }

    private func setCameraWindowLevel(_ level: NSWindow.Level) {
        guard let window = NSApp.windows.first(where: { $0.title == "totp" }) else { return }
        window.level = level
        window.attachedSheet?.level = level
    }
}

private struct CameraPreview: NSViewRepresentable {
    let session: AVCaptureSession

    func makeNSView(context: Context) -> CameraPreviewView {
        let view = CameraPreviewView()
        view.previewLayer.session = session
        return view
    }

    func updateNSView(_ nsView: CameraPreviewView, context: Context) {}
}

private final class CameraPreviewView: NSView {
    let previewLayer = AVCaptureVideoPreviewLayer()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        previewLayer.videoGravity = .resizeAspectFill
        previewLayer.backgroundColor = NSColor.black.cgColor
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func makeBackingLayer() -> CALayer {
        previewLayer
    }

    override func layout() {
        super.layout()
        previewLayer.frame = bounds
    }
}
