import AppKit
import AVFoundation
import CoreMedia
import QuartzCore
import SwiftUI
import Vision

struct CameraScanSheet: View {
    var onCode: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @StateObject private var camera = CameraSessionModel()

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text("扫描二维码")
                    .font(.system(size: 15, weight: .semibold))
                Spacer()
            }

            ZStack {
                CameraPreviewView(session: camera.session)
                    .opacity(camera.status == .running ? 1 : 0)

                switch camera.status {
                case .idle, .requesting:
                    VStack(spacing: 10) {
                        ProgressView()
                            .controlSize(.small)
                        Text("正在启动摄像头…")
                            .font(.system(size: 11))
                    }
                    .foregroundStyle(.white)
                case .running:
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(
                            Color.white.opacity(0.4),
                            style: StrokeStyle(lineWidth: 1, dash: [7, 6])
                        )
                        .padding(58)
                case .denied:
                    VStack(spacing: 10) {
                        Image(systemName: "video.slash")
                            .font(.system(size: 28, weight: .light))
                        Text("未获得摄像头权限")
                            .font(.system(size: 13, weight: .semibold))
                        Text("可在 系统设置 › 隐私与安全性 › 摄像头 中允许 totp")
                            .font(.system(size: 11))
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.white.opacity(0.75))
                        Button("打开系统设置") {
                            if let url = URL(
                                string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera"
                            ) {
                                NSWorkspace.shared.open(url)
                            }
                        }
                        .padding(.top, 2)
                    }
                    .foregroundStyle(.white)
                    .padding(24)
                case .failed(let message):
                    VStack(spacing: 10) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.system(size: 26, weight: .light))
                        Text(message)
                            .font(.system(size: 11))
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.white.opacity(0.8))
                    }
                    .foregroundStyle(.white)
                    .padding(24)
                }
            }
            .frame(width: 460, height: 420)
            .background(Color.black)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            HStack {
                Label("将二维码放入取景框", systemImage: "viewfinder")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Spacer()
                Button("取消") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
            }
        }
        .padding(18)
        .frame(width: 496)
        .onAppear {
            camera.onCode = { code in
                onCode(code)
                dismiss()
            }
            camera.start()
        }
        .onDisappear {
            camera.stop()
        }
    }
}

final class CameraSessionModel: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    enum Status: Equatable {
        case idle
        case requesting
        case running
        case denied
        case failed(String)
    }

    @Published private(set) var status: Status = .idle
    let session = AVCaptureSession()

    var onCode: ((String) -> Void)?

    private let sessionQueue = DispatchQueue(label: "com.lawxen.totp.camera")
    private var configured = false
    private var stopped = false
    private var reported = false
    private var frameCounter = 0

    func start() {
        guard status == .idle, !stopped else { return }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureAndRun()
        case .notDetermined:
            status = .requesting
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    guard let self, !self.stopped else { return }
                    if granted {
                        self.configureAndRun()
                    } else {
                        self.status = .denied
                    }
                }
            }
        default:
            status = .denied
        }
    }

    func stop() {
        stopped = true
        sessionQueue.async { [session] in
            if session.isRunning {
                session.stopRunning()
            }
        }
    }

    private func configureAndRun() {
        guard !configured, !stopped else { return }
        guard let device = AVCaptureDevice.default(for: .video) else {
            status = .failed("没有找到可用的摄像头")
            return
        }

        do {
            let input = try AVCaptureDeviceInput(device: device)
            let output = AVCaptureVideoDataOutput()
            output.alwaysDiscardsLateVideoFrames = true
            output.videoSettings = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
            ]

            session.beginConfiguration()
            session.sessionPreset = .high

            guard session.canAddInput(input) else {
                session.commitConfiguration()
                status = .failed("无法使用摄像头输入")
                return
            }
            session.addInput(input)

            guard session.canAddOutput(output) else {
                session.commitConfiguration()
                status = .failed("无法读取摄像头画面")
                return
            }
            session.addOutput(output)
            session.commitConfiguration()

            output.setSampleBufferDelegate(self, queue: sessionQueue)

            configured = true
            status = .running
            sessionQueue.async { [session] in
                session.startRunning()
            }
        } catch {
            status = .failed(error.localizedDescription)
        }
    }

    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard !reported else { return }
        frameCounter += 1
        // About 5 detections per second at the usual 30 fps.
        guard frameCounter % 5 == 0 else { return }
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        let request = VNDetectBarcodesRequest()
        request.symbologies = [.qr]
        let handler = VNImageRequestHandler(
            cvPixelBuffer: pixelBuffer,
            orientation: .up,
            options: [:]
        )
        do {
            try handler.perform([request])
        } catch {
            return
        }

        for observation in request.results ?? [] {
            guard let value = observation.payloadStringValue, !value.isEmpty else {
                continue
            }
            reported = true
            DispatchQueue.main.async { [weak self] in
                self?.stop()
                self?.onCode?(value)
            }
            break
        }
    }
}

struct CameraPreviewView: NSViewRepresentable {
    let session: AVCaptureSession

    func makeNSView(context: Context) -> CameraPreviewNSView {
        CameraPreviewNSView(session: session)
    }

    func updateNSView(_ nsView: CameraPreviewNSView, context: Context) {}
}

final class CameraPreviewNSView: NSView {
    private let previewLayer: AVCaptureVideoPreviewLayer

    init(session: AVCaptureSession) {
        previewLayer = AVCaptureVideoPreviewLayer(session: session)
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        previewLayer.videoGravity = .resizeAspectFill
        layer?.addSublayer(previewLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        previewLayer.frame = bounds
    }
}
