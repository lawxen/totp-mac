import AppKit
import SwiftUI
import TotpCore
import UniformTypeIdentifiers

struct EntryExportSheet: View {
    let entry: Entry

    @Environment(\.dismiss) private var dismiss
    @State private var status: String?
    @State private var statusToken = UUID()

    private var uri: String {
        OTPAuthURI.make(for: entry)
    }

    private var qrImage: NSImage? {
        guard let cgImage = QRCodeImage.make(for: uri) else { return nil }
        return NSImage(
            cgImage: cgImage,
            size: NSSize(width: cgImage.width, height: cgImage.height)
        )
    }

    private var fileBase: String {
        let raw = [entry.issuer, entry.account]
            .filter { !$0.isEmpty }
            .joined(separator: "-")
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_."))
        let cleaned = raw.unicodeScalars
            .map { allowed.contains($0) ? String($0) : "-" }
            .joined()
        let trimmed = cleaned.trimmingCharacters(in: CharacterSet(charactersIn: "-_."))
        return trimmed.isEmpty ? "totp" : trimmed
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text("导出验证码")
                    .font(.system(size: 17, weight: .semibold))
                Text(entry.subtitleText.isEmpty ? entry.title : "\(entry.title) · \(entry.subtitleText)")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            if let qrImage {
                HStack {
                    Spacer()
                    Image(nsImage: qrImage)
                        .interpolation(.none)
                        .resizable()
                        .frame(width: 260, height: 260)
                        .padding(14)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    Spacer()
                }
            } else {
                Text("二维码生成失败")
                    .font(.system(size: 12))
                    .foregroundStyle(.red)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("otpauth 文本")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                Text(uri)
                    .font(.system(size: 10.5, design: .monospaced))
                    .textSelection(.enabled)
                    .lineLimit(4)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color(nsColor: .textBackgroundColor))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.12))
                    )
            }

            if let status {
                Text(status)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 8) {
                Button("复制文本") {
                    copyText()
                }
                .buttonStyle(.borderedProminent)

                Button("保存文本…") {
                    saveText()
                }
                .buttonStyle(.bordered)

                Button("保存二维码…") {
                    saveQRCode()
                }
                .buttonStyle(.bordered)

                Spacer()

                Button("关闭") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
            }

            Text("导出内容包含明文密钥，请妥善保管。")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
        }
        .padding(24)
        .frame(width: 500)
    }

    private func copyText() {
        guard !uri.isEmpty else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(uri, forType: .string)
        showStatus("已复制 otpauth 文本")
    }

    private func saveText() {
        guard !uri.isEmpty else { return }
        let panel = NSSavePanel()
        panel.title = "导出 otpauth 文本"
        panel.nameFieldStringValue = "\(fileBase).txt"
        panel.allowedContentTypes = [.plainText]
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try (uri + "\n").write(to: url, atomically: true, encoding: .utf8)
            try? FileManager.default.setAttributes(
                [.posixPermissions: 0o600],
                ofItemAtPath: url.path
            )
            showStatus("已保存文本")
        } catch {
            showStatus("保存失败：\(error.localizedDescription)")
        }
    }

    private func saveQRCode() {
        guard let cgImage = QRCodeImage.make(for: uri),
              let data = NSBitmapImageRep(cgImage: cgImage)
                .representation(using: .png, properties: [:]) else {
            showStatus("二维码生成失败")
            return
        }
        let panel = NSSavePanel()
        panel.title = "导出二维码"
        panel.nameFieldStringValue = "\(fileBase)-qr.png"
        panel.allowedContentTypes = [.png]
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try data.write(to: url, options: [.atomic])
            try? FileManager.default.setAttributes(
                [.posixPermissions: 0o600],
                ofItemAtPath: url.path
            )
            showStatus("已保存二维码")
        } catch {
            showStatus("保存失败：\(error.localizedDescription)")
        }
    }

    private func showStatus(_ text: String) {
        status = text
        let token = UUID()
        statusToken = token
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            if statusToken == token {
                status = nil
            }
        }
    }
}
