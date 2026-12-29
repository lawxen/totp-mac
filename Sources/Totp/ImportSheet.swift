import AppKit
import TotpCore
import SwiftUI
import UniformTypeIdentifiers

struct ImportSheet: View {
    @ObservedObject var store: EntryStore
    var onImported: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var errors: [String] = []
    @State private var info: String?
    @State private var showFileImporter = false
    @State private var decodingImage = false
    @State private var showCameraScanner = false
    @FocusState private var textFocused: Bool

    var body: some View {
        Group {
            if showCameraScanner {
                CameraScannerView(
                    onScan: { payload in
                        showCameraScanner = false
                        importPayload(payload)
                    },
                    onCancel: { showCameraScanner = false }
                )
            } else {
                importForm
            }
        }
        .padding(24)
        .frame(width: 560)
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.image],
            allowsMultipleSelection: false
        ) { result in
            handleFileResult(result)
        }
    }

    private var importForm: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L10n.t("导入验证码"))
                .font(.system(size: 17, weight: .semibold))
            Text(L10n.t("支持 otpauth:// 链接、Google Authenticator 导出的链接，以及 Base32 密钥；每行一条。"))
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                Button {
                    showCameraScanner = true
                } label: {
                    Label(L10n.t("摄像头扫码"), systemImage: "camera")
                }
                .buttonStyle(.bordered)
                Button {
                    showFileImporter = true
                } label: {
                    Label(L10n.t("从图片导入…"), systemImage: "photo")
                }
                .buttonStyle(.bordered)
                if decodingImage {
                    ProgressView()
                        .controlSize(.small)
                    Text(L10n.t("正在识别…"))
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(L10n.t("支持摄像头 / 二维码截图 / 照片"))
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.t("粘贴链接或密钥"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)

                ZStack(alignment: .topLeading) {
                    TextEditor(text: $text)
                        .font(.system(size: 12, design: .monospaced))
                        .scrollContentBackground(.hidden)
                        .focused($textFocused)
                        .padding(4)

                    if text.isEmpty {
                        Text("otpauth://totp/Example:you@example.com?secret=...\notpauth-migration://offline?data=...\nJBSW Y3DP EHPK 3PXP")
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 10)
                            .allowsHitTesting(false)
                    }
                }
                .frame(height: 148)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color(nsColor: .textBackgroundColor))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.12))
                )
            }

            if let info {
                Text(info)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            if !errors.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(errors.indices, id: \.self) { index in
                            Text("• \(errors[index])")
                                .font(.system(size: 10.5))
                                .foregroundStyle(.red)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 76)
            }

            Text(L10n.t("Google Authenticator：转移验证码 → 导出账号 → 显示二维码 → 用「摄像头扫码」或「从图片导入」。"))
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Spacer()
                Button(L10n.t("关闭")) {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                Button(L10n.t("导入")) {
                    importText()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                textFocused = true
            }
        }
    }

    private func importText() {
        runImport { try store.importText(text) }
    }

    private func runImport(_ operation: () throws -> ImportSummary) {
        errors = []
        info = nil
        do {
            apply(try operation())
        } catch {
            errors = [error.localizedDescription]
        }
    }

    private func apply(_ summary: ImportSummary) {
        if summary.imported > 0 {
            var message = L10n.f("已导入 %@ 个验证码", String(summary.imported))
            if summary.skipped > 0 {
                message += L10n.f("，跳过 %@ 个", String(summary.skipped))
            }
            onImported(message)
            dismiss()
            return
        }
        if summary.duplicateSkipped > 0 {
            info = L10n.f("已跳过 %@ 个已存在的验证码。", String(summary.duplicateSkipped))
        }
        errors = summary.errors
        if summary.errors.isEmpty && summary.skipped == 0 {
            info = L10n.t("没有可导入的验证码。")
        }
    }

    private func handleFileResult(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            errors = [error.localizedDescription]
        case .success(let urls):
            guard let url = urls.first else { return }
            errors = []
            info = nil
            decodingImage = true
            DispatchQueue.global(qos: .userInitiated).async {
                let accessing = url.startAccessingSecurityScopedResource()
                let payload = ImageQRDecoder.decode(url: url)
                if accessing {
                    url.stopAccessingSecurityScopedResource()
                }
                DispatchQueue.main.async {
                    decodingImage = false
                    guard let payload else {
                        errors = [L10n.t("未在图片中找到二维码，请换一张更清晰的截图或照片。")]
                        return
                    }
                    importPayload(payload)
                }
            }
        }
    }

    private func importPayload(_ payload: String) {
        runImport { try store.importPayload(payload) }
    }
}
