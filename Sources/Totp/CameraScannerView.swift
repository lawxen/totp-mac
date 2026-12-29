import AppKit
import AVFoundation
import SwiftUI

final class CameraScannerModel: NSObject, ObservableObject, AVCaptureMetadataOutputObjectsDelegate {
    @Published var status: String?
    let session = AVCaptureSession()
    var onCode: ((String) -> Void)?

    private let sessionQueue = DispatchQueue(label: "com.lawxen.totp.camera")
    private var configured = false
    private var handled = false
    private var isStarted = false

    func start() {
        isStarted = true
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureAndStart()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    guard let self, self.isStarted else { return }
                    if granted {
                        self.configureAndStart()
                    } else {
                        self.status = "未获得摄像头权限，请在系统设置中允许 totp 使用摄像头。"
                    }
                }
            }
        case .denied, .restricted:
            status = "未获得摄像头权限，请在系统设置中允许 totp 使用摄像头。"
        @unknown default:
            status = "无法访问摄像头。"
        }
    }

    private func configureAndStart() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if !self.configured {
                self.session.beginConfiguration()
                guard let device = AVCaptureDevice.default(for: .video),
                      let input = try? AVCaptureDeviceInput(device: device),
                      self.session.canAddInput(input) else {
                    self.session.commitConfiguration()
                    self.publishStatus("未检测到可用的摄像头。")
                    return
                }
                self.session.addInput(input)

                let output = AVCaptureMetadataOutput()
                guard self.session.canAddOutput(output) else {
                    self.session.commitConfiguration()
                    self.publishStatus("无法启用二维码识别。")
                    return
                }
                self.session.addOutput(output)
                output.setMetadataObjectsDelegate(self, queue: .main)
                guard output.availableMetadataObjectTypes.contains(.qr) else {
                    self.session.commitConfiguration()
                    self.publishStatus("此摄像头不支持二维码识别。")
                    return
                }
                output.metadataObjectTypes = [.qr]
                self.configured = true
                self.session.commitConfiguration()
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

    func metadataOutput(
        _ output: AVCaptureMetadataOutput,
        didOutput metadataObjects: [AVMetadataObject],
        from connection: AVCaptureConnection
    ) {
        guard !handled,
              let object = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              object.type == .qr,
              let value = object.stringValue,
              !value.isEmpty else {
            return
        }
        handled = true
        onCode?(value)
    }
}

struct CameraScannerView: View {
    var onScan: (String) -> Void
    var onCancel: () -> Void

    @StateObject private var model = CameraScannerModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("摄像头扫码")
                .font(.system(size: 17, weight: .semibold))
            Text("将二维码放入画面中，识别后会自动导入。")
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
                Button("关闭", action: onCancel)
                    .keyboardShortcut(.cancelAction)
            }
        }
        .onAppear {
            model.onCode = onScan
            model.start()
        }
        .onDisappear {
            model.stop()
        }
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
