import AppKit
import TotpCore
import SwiftUI
import UniformTypeIdentifiers

struct ManageView: View {
    @ObservedObject var store: EntryStore

    @AppStorage(AppSettings.quickPanelLimitKey)
    private var quickPanelLimit = AppSettings.defaultQuickPanelLimit
    @AppStorage(L10n.settingKey)
    private var appLanguage = AppLanguage.system.rawValue
    // Plain @State so the whole management window is not re-rendered every
    // second; only TOTPCodeDisplay observes the clock.
    @State private var clock = SecondClock()
    @State private var isWindowMinimized = false
    @State private var isAppHidden = false
    @State private var query = ""
    @State private var activeSheet: ActiveSheet?
    @State private var deleteEntry: Entry?
    @State private var toastText: String?
    @State private var toastWorkItem: DispatchWorkItem?

    private enum ActiveSheet: Identifiable {
        case add
        case importText
        case edit(Entry)
        case export(Entry)

        var id: String {
            switch self {
            case .add: return "add"
            case .importText: return "import"
            case .edit(let entry): return "edit-\(entry.id)"
            case .export(let entry): return "export-\(entry.id)"
            }
        }
    }

    private static func manageOrder(_ left: Entry, _ right: Entry) -> Bool {
        let order = left.title.localizedStandardCompare(right.title)
        if order == .orderedSame {
            return left.account.localizedStandardCompare(right.account) == .orderedAscending
        }
        return order == .orderedAscending
    }

    private var filteredEntries: [Entry] {
        store.entries
            .filter { $0.matches(query) }
            .sorted(by: Self.manageOrder)
    }

    var body: some View {
        let _ = appLanguage
        let entries = filteredEntries
        return ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                header
                divider
                content(entries)
                divider
                footer(entries)
            }
            if let toastText {
                ToastView(text: toastText)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .zIndex(2)
            }
        }
        .frame(minWidth: 860, minHeight: 540)
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear {
            isAppHidden = NSApp.isHidden
            updateClockState()
        }
        .onDisappear {
            clock.stop()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didMiniaturizeNotification)) { notification in
            guard let window = notification.object as? NSWindow, window.title == "totp" else { return }
            isWindowMinimized = true
            updateClockState()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didDeminiaturizeNotification)) { notification in
            guard let window = notification.object as? NSWindow, window.title == "totp" else { return }
            isWindowMinimized = false
            updateClockState()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didHideNotification)) { _ in
            isAppHidden = true
            updateClockState()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didUnhideNotification)) { _ in
            isAppHidden = false
            updateClockState()
        }
        .sheet(item: $activeSheet, onDismiss: {
            activeSheet = nil
            bringManageWindowToFront()
        }) { sheet in
            switch sheet {
            case .add:
                AddEntrySheet(store: store) { message in showToast(message) }
            case .importText:
                ImportSheet(store: store) { message in showToast(message) }
            case .edit(let entry):
                EditEntrySheet(store: store, entry: entry) { message in showToast(message) }
            case .export(let entry):
                EntryExportSheet(entry: entry)
            }
        }
        .confirmationDialog(
            L10n.t("删除这个验证码？"),
            isPresented: Binding(
                get: { deleteEntry != nil },
                set: { if !$0 { deleteEntry = nil } }
            ),
            titleVisibility: .visible,
            presenting: deleteEntry
        ) { entry in
            Button(L10n.t("删除"), role: .destructive) {
                do {
                    try store.delete(id: entry.id)
                    showToast(L10n.t("已删除"))
                } catch {
                    showToast(error.localizedDescription)
                }
                deleteEntry = nil
            }
            Button(L10n.t("取消"), role: .cancel) {
                deleteEntry = nil
            }
        } message: { entry in
            Text(L10n.f("「%@」删除后无法恢复。", entry.title))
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

            SearchField(text: $query, placeholder: L10n.t("搜索发行方或账户"))
                .frame(width: 260)

            Spacer(minLength: 12)

            Button {
                activeSheet = .importText
            } label: {
                Label(L10n.t("导入"), systemImage: "square.and.arrow.down")
            }
            .buttonStyle(.bordered)
            .help(L10n.t("从链接、密钥或图片导入"))

            Button {
                exportAll()
            } label: {
                Label(L10n.t("导出"), systemImage: "square.and.arrow.up")
            }
            .buttonStyle(.bordered)
            .disabled(store.entries.isEmpty)
            .help(L10n.t("导出全部验证码为 otpauth:// 文本"))

            Button {
                activeSheet = .add
            } label: {
                Label(L10n.t("添加"), systemImage: "plus")
            }
            .buttonStyle(.borderedProminent)
            .help(L10n.t("手动添加验证码"))

            Menu {
                Menu(L10n.f("快捷面板显示数量（%@ 个）", String(AppSettings.clamp(quickPanelLimit)))) {
                    ForEach(AppSettings.quickPanelLimitOptions, id: \.self) { count in
                        Button {
                            quickPanelLimit = count
                        } label: {
                            if AppSettings.clamp(quickPanelLimit) == count {
                                Label(L10n.f("%@ 个", String(count)), systemImage: "checkmark")
                            } else {
                                Text(L10n.f("%@ 个", String(count)))
                            }
                        }
                    }
                }
                Menu(L10n.t("语言")) {
                    ForEach(AppLanguage.allCases, id: \.self) { language in
                        Button {
                            appLanguage = language.rawValue
                        } label: {
                            if appLanguage == language.rawValue {
                                Label(language.displayName, systemImage: "checkmark")
                            } else {
                                Text(language.displayName)
                            }
                        }
                    }
                }
                Divider()
                Button(L10n.t("打开数据文件夹")) {
                    store.ensureDataDirectory()
                    NSWorkspace.shared.open(store.dataDirectory)
                }
                Divider()
                Button(L10n.t("退出 totp")) {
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
            .help(L10n.t("更多"))
        }
        .padding(.horizontal, 20)
        .frame(height: 64)
    }

    @ViewBuilder
    private func content(_ entries: [Entry]) -> some View {
        if store.entries.isEmpty {
            emptyState
        } else if entries.isEmpty {
            VStack(spacing: 8) {
                Spacer()
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 26, weight: .light))
                    .foregroundStyle(.tertiary)
                Text(L10n.t("未找到匹配的验证码"))
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView(.vertical, showsIndicators: true) {
                LazyVStack(spacing: 0) {
                    ForEach(entries) { entry in
                        ManageRow(
                            entry: entry,
                            clock: clock,
                            onCopy: { copy(entry) },
                            onExport: { activeSheet = .export(entry) },
                            onEdit: { activeSheet = .edit(entry) },
                            onDelete: { deleteEntry = entry }
                        )
                        if entry.id != entries.last?.id {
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
            Text(L10n.t("还没有验证码"))
                .font(.system(size: 17, weight: .semibold))
            Text(L10n.t("导入 Google Authenticator、从图片导入，或手动添加"))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            HStack(spacing: 10) {
                Button(L10n.t("导入验证码")) { activeSheet = .importText }
                    .buttonStyle(.borderedProminent)
                Button(L10n.t("手动添加")) { activeSheet = .add }
                    .buttonStyle(.bordered)
            }
            .padding(.top, 4)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func footer(_ entries: [Entry]) -> some View {
        HStack(spacing: 6) {
            Text(L10n.f("共 %@ 个验证码", String(store.entries.count)))
            if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(L10n.f("· 匹配 %@ 个", String(entries.count)))
            }
            Spacer()
            Label(L10n.t("数据仅保存在本机"), systemImage: "lock.fill")
        }
        .font(.system(size: 10.5))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 20)
        .frame(height: 34)
    }

    private func exportAll() {
        let entries = store.entries.sorted(by: Self.manageOrder)
        guard !entries.isEmpty else {
            showToast(L10n.t("还没有验证码可导出"))
            return
        }

        let text = OTPAuthURI.makeText(for: entries)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"

        let panel = NSSavePanel()
        panel.title = L10n.t("导出全部验证码")
        panel.prompt = L10n.t("导出")
        panel.nameFieldStringValue = "totp-export-\(formatter.string(from: Date())).txt"
        panel.allowedContentTypes = [.plainText]
        panel.canCreateDirectories = true

        let completion: (NSApplication.ModalResponse) -> Void = { response in
            guard response == .OK, let url = panel.url else { return }
            do {
                try SecureFile.write(Data(text.utf8), to: url)
                showToast(L10n.f("已导出 %@ 个验证码", String(entries.count)))
            } catch {
                showToast(L10n.f("导出失败：%@", error.localizedDescription))
            }
        }

        if let window = NSApp.keyWindow {
            panel.beginSheetModal(for: window, completionHandler: completion)
        } else {
            panel.begin(completionHandler: completion)
        }
    }

    private func copy(_ entry: Entry) {
        guard let result = entry.code(at: clock.now) else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(result.code, forType: .string)
        store.touch(id: entry.id)
        showToast(L10n.t("已复制"))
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

    private func bringManageWindowToFront() {
        if #available(macOS 14.0, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
        if let window = NSApp.windows.first(where: { $0.title == "totp" && $0.isVisible }) {
            window.makeKeyAndOrderFront(nil)
            window.orderFrontRegardless()
        }
    }

    private func updateClockState() {
        if isWindowMinimized || isAppHidden {
            clock.stop()
        } else {
            // start() refreshes `now` immediately and realigns the timer.
            clock.start()
        }
    }
}

private struct ManageRow: View {
    let entry: Entry
    let clock: SecondClock
    let onCopy: () -> Void
    let onExport: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    @State private var hovering = false

    var body: some View {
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

            TOTPCodeDisplay(
                entry: entry,
                clock: clock,
                fontSize: 17,
                frameWidth: 156
            )

            HStack(spacing: 4) {
                RowActionButton(systemImage: "doc.on.doc", help: L10n.t("复制"), action: onCopy)
                RowActionButton(
                    systemImage: "square.and.arrow.up",
                    help: L10n.t("导出二维码或文本"),
                    action: onExport
                )
                RowActionButton(systemImage: "pencil", help: L10n.t("编辑"), action: onEdit)
                RowActionButton(
                    systemImage: "trash",
                    help: L10n.t("删除"),
                    isDestructive: true,
                    action: onDelete
                )
            }
            .frame(width: 118)
        }
        .padding(.horizontal, 18)
        .frame(height: 62)
        .background(hovering ? Color.primary.opacity(0.035) : Color.clear)
        .onHover { hovering = $0 }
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
