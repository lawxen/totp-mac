import AppKit
import TotpCore
import SwiftUI
import UniformTypeIdentifiers

struct ManageView: View {
    @ObservedObject var store: EntryStore

    @AppStorage(AppSettings.quickPanelLimitKey)
    private var quickPanelLimit = AppSettings.defaultQuickPanelLimit
    @State private var query = ""
    @State private var activeSheet: ActiveSheet?
    @State private var deleteEntry: Entry?
    @State private var toastText: String?
    @State private var toastWorkItem: DispatchWorkItem?

    private enum ActiveSheet: Identifiable {
        case add
        case importText
        case scanner
        case edit(Entry)

        var id: String {
            switch self {
            case .add: return "add"
            case .importText: return "import"
            case .scanner: return "scanner"
            case .edit(let entry): return "edit-\(entry.id)"
            }
        }
    }

    private var filteredEntries: [Entry] {
        let value = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered = store.entries.filter { entry in
            value.isEmpty
                || entry.issuer.localizedCaseInsensitiveContains(value)
                || entry.account.localizedCaseInsensitiveContains(value)
                || entry.title.localizedCaseInsensitiveContains(value)
        }
        return filtered.sorted { left, right in
            let order = left.title.localizedStandardCompare(right.title)
            if order == .orderedSame {
                return left.account.localizedStandardCompare(right.account) == .orderedAscending
            }
            return order == .orderedAscending
        }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                header
                divider
                content
                divider
                footer
            }
            if let toastText {
                ToastView(text: toastText)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .zIndex(2)
            }
        }
        .frame(minWidth: 860, minHeight: 540)
        .background(Color(nsColor: .windowBackgroundColor))
        .sheet(item: $activeSheet, onDismiss: { activeSheet = nil }) { sheet in
            switch sheet {
            case .add:
                AddEntrySheet(store: store) { message in showToast(message) }
            case .importText:
                ImportSheet(store: store) { message in showToast(message) }
            case .scanner:
                CameraScanSheet { payload in importPayload(payload) }
            case .edit(let entry):
                EditEntrySheet(store: store, entry: entry) { _ in showToast("已保存") }
            }
        }
        .confirmationDialog(
            "删除这个验证码？",
            isPresented: Binding(
                get: { deleteEntry != nil },
                set: { if !$0 { deleteEntry = nil } }
            ),
            titleVisibility: .visible,
            presenting: deleteEntry
        ) { entry in
            Button("删除", role: .destructive) {
                do {
                    try store.delete(id: entry.id)
                    showToast("已删除")
                } catch {
                    showToast(error.localizedDescription)
                }
                deleteEntry = nil
            }
            Button("取消", role: .cancel) {
                deleteEntry = nil
            }
        } message: { entry in
            Text("「\(entry.title)」删除后无法恢复。")
        }
    }

    private var divider: some View {
        Divider().overlay(Color.primary.opacity(0.06))
    }

    private var header: some View {
        HStack(spacing: 14) {
            HStack(spacing: 9) {
                AppGlyph(size: 15)
                Text("totp")
                    .font(.system(size: 15, weight: .semibold))
            }

            SearchField(text: $query, placeholder: "搜索发行方或账户")
                .frame(width: 260)

            Spacer(minLength: 12)

            Button {
                activeSheet = .scanner
            } label: {
                Label("扫码", systemImage: "qrcode.viewfinder")
            }
            .buttonStyle(.bordered)
            .help("用摄像头扫描二维码")

            Button {
                activeSheet = .importText
            } label: {
                Label("导入", systemImage: "square.and.arrow.down")
            }
            .buttonStyle(.bordered)
            .help("从链接、密钥或图片导入")

            Button {
                exportAll()
            } label: {
                Label("导出", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(.bordered)
            .disabled(store.entries.isEmpty)
            .help("导出全部验证码为 otpauth:// 文本")

            Button {
                activeSheet = .add
            } label: {
                Label("添加", systemImage: "plus")
            }
            .buttonStyle(.borderedProminent)
            .help("手动添加验证码")

            Menu {
                Menu("快捷面板显示数量（\(AppSettings.clamp(quickPanelLimit)) 个）") {
                    ForEach(AppSettings.quickPanelLimitOptions, id: \.self) { count in
                        Button {
                            quickPanelLimit = count
                        } label: {
                            if AppSettings.clamp(quickPanelLimit) == count {
                                Label("\(count) 个", systemImage: "checkmark")
                            } else {
                                Text("\(count) 个")
                            }
                        }
                    }
                }
                Divider()
                Button("打开数据文件夹") {
                    try? FileManager.default.createDirectory(
                        at: store.dataDirectory,
                        withIntermediateDirectories: true
                    )
                    NSWorkspace.shared.open(store.dataDirectory)
                }
                Divider()
                Button("退出 totp") {
                    NSApp.terminate(nil)
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.system(size: 13, weight: .medium))
                    .frame(width: 26, height: 26)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .frame(width: 26)
            .help("更多")
        }
        .padding(.horizontal, 20)
        .frame(height: 64)
    }

    @ViewBuilder
    private var content: some View {
        if store.entries.isEmpty {
            emptyState
        } else if filteredEntries.isEmpty {
            VStack(spacing: 8) {
                Spacer()
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 26, weight: .light))
                    .foregroundStyle(.tertiary)
                Text("未找到匹配的验证码")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView(.vertical, showsIndicators: true) {
                LazyVStack(spacing: 0) {
                    ForEach(filteredEntries) { entry in
                        ManageRow(
                            entry: entry,
                            onCopy: { copy(entry) },
                            onEdit: { activeSheet = .edit(entry) },
                            onDelete: { deleteEntry = entry }
                        )
                        if entry.id != filteredEntries.last?.id {
                            Divider().padding(.leading, 18)
                        }
                    }
                }
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(nsColor: .textBackgroundColor))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.07))
                )
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Spacer()
            AppGlyph(size: 34)
            Text("还没有验证码")
                .font(.system(size: 17, weight: .semibold))
            Text("用摄像头扫码，导入 Google Authenticator，或手动添加")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            HStack(spacing: 10) {
                Button("扫码导入") { activeSheet = .scanner }
                    .buttonStyle(.borderedProminent)
                Button("手动添加") { activeSheet = .add }
                    .buttonStyle(.bordered)
                Button("导入链接") { activeSheet = .importText }
                    .buttonStyle(.borderless)
            }
            .padding(.top, 4)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var footer: some View {
        HStack(spacing: 6) {
            Text("共 \(store.entries.count) 个验证码")
            if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text("· 匹配 \(filteredEntries.count) 个")
            }
            Spacer()
            Label("数据仅保存在本机", systemImage: "lock.fill")
        }
        .font(.system(size: 10.5))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 20)
        .frame(height: 34)
    }

    private func exportAll() {
        let entries = store.entries.sorted { left, right in
            let order = left.title.localizedStandardCompare(right.title)
            if order == .orderedSame {
                return left.account.localizedStandardCompare(right.account) == .orderedAscending
            }
            return order == .orderedAscending
        }
        guard !entries.isEmpty else {
            showToast("还没有验证码可导出")
            return
        }

        let text = OTPAuthURI.makeText(for: entries)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"

        let panel = NSSavePanel()
        panel.title = "导出全部验证码"
        panel.prompt = "导出"
        panel.nameFieldStringValue = "totp-export-\(formatter.string(from: Date())).txt"
        panel.allowedContentTypes = [.plainText]
        panel.canCreateDirectories = true

        let completion: (NSApplication.ModalResponse) -> Void = { response in
            guard response == .OK, let url = panel.url else { return }
            do {
                try text.write(to: url, atomically: true, encoding: .utf8)
                try? FileManager.default.setAttributes(
                    [.posixPermissions: 0o600],
                    ofItemAtPath: url.path
                )
                showToast("已导出 \(entries.count) 个验证码")
            } catch {
                showToast("导出失败：\(error.localizedDescription)")
            }
        }

        if let window = NSApp.keyWindow {
            panel.beginSheetModal(for: window, completionHandler: completion)
        } else {
            panel.begin(completionHandler: completion)
        }
    }

    private func copy(_ entry: Entry) {
        guard let result = entry.currentCode else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(result.code, forType: .string)
        store.touch(id: entry.id)
        showToast("已复制 \(TOTP.format(result.code))")
    }

    private func importPayload(_ payload: String) {
        do {
            let summary = try store.importPayload(payload)
            if summary.imported > 0 {
                var message = "已导入 \(summary.imported) 个验证码"
                if summary.skipped > 0 {
                    message += "，跳过 \(summary.skipped) 个"
                }
                showToast(message)
            } else if summary.skipped > 0 {
                showToast("已存在，跳过 \(summary.skipped) 个")
            } else if let error = summary.errors.first {
                showToast(error)
            } else {
                showToast("没有可导入的验证码")
            }
        } catch {
            showToast(error.localizedDescription)
        }
    }

    private func showToast(_ text: String) {
        toastWorkItem?.cancel()
        withAnimation(.easeOut(duration: 0.18)) {
            toastText = text
        }
        let item = DispatchWorkItem {
            withAnimation(.easeIn(duration: 0.2)) {
                toastText = nil
            }
        }
        toastWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2, execute: item)
    }
}

private struct ManageRow: View {
    let entry: Entry
    let onCopy: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    @State private var hovering = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let result = entry.code(at: context.date)
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.title)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                    HStack(spacing: 7) {
                        if !entry.subtitleText.isEmpty {
                            Text(entry.subtitleText)
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        if entry.algorithm != "SHA1" || entry.digits != 6 || entry.period != 30 {
                            Text(entry.metadataText)
                                .font(.system(size: 9.5, design: .monospaced))
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .trailing, spacing: 6) {
                    Text(result.map { TOTP.format($0.code) } ?? "------")
                        .font(.system(size: 17, weight: .semibold, design: .monospaced))
                        .monospacedDigit()
                        .lineLimit(1)
                    HStack(spacing: 7) {
                        CountdownBar(
                            remaining: result?.remaining ?? 0,
                            period: entry.period,
                            width: 54
                        )
                        Text("\(result?.remaining ?? 0)s")
                            .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 24, alignment: .trailing)
                    }
                }
                .frame(width: 156, alignment: .trailing)

                HStack(spacing: 4) {
                    RowActionButton(systemImage: "doc.on.doc", help: "复制", action: onCopy)
                    RowActionButton(systemImage: "pencil", help: "编辑", action: onEdit)
                    RowActionButton(
                        systemImage: "trash",
                        help: "删除",
                        isDestructive: true,
                        action: onDelete
                    )
                }
                .frame(width: 90)
            }
            .padding(.horizontal, 18)
            .frame(height: 62)
            .background(hovering ? Color.primary.opacity(0.035) : Color.clear)
            .onHover { hovering = $0 }
        }
    }
}

private struct RowActionButton: View {
    let systemImage: String
    let help: String
    var isDestructive: Bool = false
    let action: () -> Void

    @State private var hovering = false

    private var foreground: Color {
        if isDestructive {
            return hovering ? .red : .secondary
        }
        return hovering ? .primary : .secondary
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 12, weight: .medium))
                .frame(width: 26, height: 26)
                .foregroundStyle(foreground)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(hovering ? Color.primary.opacity(0.08) : Color.clear)
                )
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(help)
    }
}
