import AppKit
import TotpCore
import SwiftUI

struct QuickPanelView: View {
    @ObservedObject var store: EntryStore
    var availableHeight: CGFloat = 900
    let onOpenManage: () -> Void
    let onClose: () -> Void
    let onHeightChange: (CGFloat) -> Void

    @AppStorage(AppSettings.quickPanelLimitKey)
    private var quickPanelLimit = AppSettings.defaultQuickPanelLimit
    @AppStorage(L10n.settingKey)
    private var appLanguage = AppLanguage.system.rawValue
    // Plain @State, not @StateObject: the panel itself must not be
    // invalidated every second (that would dismiss the footer count menu
    // while the user is choosing a value). Only TOTPCodeDisplay subscribes.
    @State private var clock = SecondClock()
    @State private var query = ""
    @State private var copiedID: String?
    @State private var copyWorkItem: DispatchWorkItem?
    @State private var pendingTouchID: String?

    private var effectiveLimit: Int {
        AppSettings.clamp(quickPanelLimit)
    }

    private var panelHeight: CGFloat {
        QuickPanelLayout.height(
            rowCount: min(effectiveLimit, store.entries.count),
            availableHeight: availableHeight
        )
    }

    private var filteredEntries: [Entry] {
        let value = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.isEmpty {
            return Array(store.entries.prefix(effectiveLimit))
        }
        return store.entries.filter { $0.matches(value) }
    }

    var body: some View {
        let _ = appLanguage
        let entries = filteredEntries
        return VStack(spacing: 0) {
            header
            divider
            content(entries)
            divider
            footer(entries)
        }
        .frame(width: QuickPanelLayout.width, height: panelHeight)
        .background(Color(nsColor: .windowBackgroundColor))
        .onExitCommand { onClose() }
        .onAppear {
            clock.start()
        }
        .onDisappear {
            copyWorkItem?.cancel()
            copyWorkItem = nil
            finishPendingCopy()
            clock.stop()
        }
        .onChange(of: quickPanelLimit) { _ in
            onHeightChange(panelHeight)
        }
        .onChange(of: store.entries.count) { _ in
            onHeightChange(panelHeight)
        }
    }

    private var divider: some View {
        Divider().overlay(Color.primary.opacity(0.06))
    }

    private var header: some View {
        HStack(spacing: 8) {
            SearchField(text: $query, placeholder: L10n.t("搜索验证码"), autofocus: true)
            Button(action: onOpenManage) {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 12, weight: .medium))
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.primary.opacity(0.055))
            )
            .help(L10n.t("管理全部验证码"))
        }
        .padding(.horizontal, 12)
        .frame(height: 50)
    }

    @ViewBuilder
    private func content(_ entries: [Entry]) -> some View {
        if store.entries.isEmpty {
            emptyState
        } else if entries.isEmpty {
            VStack(spacing: 8) {
                Spacer()
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 24, weight: .light))
                    .foregroundStyle(.tertiary)
                Text(L10n.t("未找到匹配的验证码"))
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView(.vertical, showsIndicators: true) {
                LazyVStack(spacing: 0) {
                    ForEach(entries) { entry in
                        QuickRow(
                            entry: entry,
                            clock: clock,
                            copied: copiedID == entry.id,
                            onCopy: { copy(entry) }
                        )
                        if entry.id != entries.last?.id {
                            Divider().padding(.leading, 16)
                        }
                    }
                }
                .padding(.vertical, 6)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Spacer()
            AppGlyph(size: 30)
            Text(L10n.t("还没有验证码"))
                .font(.system(size: 14, weight: .semibold))
            Text(L10n.t("在管理窗口中导入或手动添加"))
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Button(L10n.t("打开管理窗口"), action: onOpenManage)
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .padding(.top, 4)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func footer(_ entries: [Entry]) -> some View {
        HStack(spacing: 5) {
            if store.entries.isEmpty {
                Text(L10n.t("数据仅保存在本机"))
            } else if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Menu {
                    ForEach(AppSettings.quickPanelLimitOptions, id: \.self) { count in
                        Button {
                            quickPanelLimit = count
                        } label: {
                            if effectiveLimit == count {
                                Label(L10n.f("%@ 个", String(count)), systemImage: "checkmark")
                            } else {
                                Text(L10n.f("%@ 个", String(count)))
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 3) {
                        Text(L10n.f("最近使用 · %@ 个", String(entries.count)))
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 7, weight: .bold))
                    }
                    .foregroundStyle(.secondary)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help(L10n.t("调整快捷面板显示数量（5–30）"))
            } else {
                Text(L10n.f("搜索结果 · %@ 个", String(entries.count)))
            }
            Spacer()
            if !store.entries.isEmpty {
                Button(L10n.t("管理全部验证"), action: onOpenManage)
                    .buttonStyle(.plain)
                    .foregroundStyle(.tint)
            }
        }
        .font(.system(size: 10.5))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 14)
        .frame(height: 38)
    }

    private func copy(_ entry: Entry) {
        // Use the same clock as the row so the copied code always matches
        // what the user is looking at, even right at a time-step boundary.
        guard copiedID == nil, let result = entry.code(at: clock.now) else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(result.code, forType: .string)
        copiedID = entry.id
        pendingTouchID = entry.id

        let item = DispatchWorkItem {
            finishPendingCopy()
            onClose()
        }
        copyWorkItem?.cancel()
        copyWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: item)
    }

    private func finishPendingCopy() {
        guard let id = pendingTouchID else { return }
        pendingTouchID = nil
        store.touch(id: id)
    }
}

private struct QuickRow: View {
    let entry: Entry
    let clock: SecondClock
    let copied: Bool
    let onCopy: () -> Void

    @State private var hovering = false

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.title)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                if !entry.subtitleText.isEmpty {
                    Text(entry.subtitleText)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            TOTPCodeDisplay(entry: entry, clock: clock, copied: copied)
        }
        .padding(.horizontal, 16)
        .frame(height: 48)
        .contentShape(Rectangle())
        .background(hovering ? Color.primary.opacity(0.045) : Color.clear)
        .onHover { hovering = $0 }
        .onTapGesture(perform: onCopy)
        .help(L10n.t("点击复制验证码"))
        .animation(.easeOut(duration: 0.15), value: copied)
    }
}
