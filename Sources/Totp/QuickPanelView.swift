import AppKit
import TotpCore
import SwiftUI

struct QuickPanelView: View {
    @ObservedObject var store: EntryStore
    var panelHeight: CGFloat = 600
    let onOpenManage: () -> Void
    let onClose: () -> Void

    @AppStorage(AppSettings.quickPanelLimitKey)
    private var quickPanelLimit = AppSettings.defaultQuickPanelLimit
    @State private var query = ""
    @State private var copiedID: String?

    private var effectiveLimit: Int {
        AppSettings.clamp(quickPanelLimit)
    }

    private var filteredEntries: [Entry] {
        let value = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.isEmpty {
            return Array(store.entries.prefix(effectiveLimit))
        }
        return store.entries.filter { entry in
            entry.issuer.localizedCaseInsensitiveContains(value)
                || entry.account.localizedCaseInsensitiveContains(value)
                || entry.title.localizedCaseInsensitiveContains(value)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            divider
            content
            divider
            footer
        }
        .frame(width: 380, height: panelHeight)
        .background(Color(nsColor: .windowBackgroundColor))
        .onExitCommand { onClose() }
    }

    private var divider: some View {
        Divider().overlay(Color.primary.opacity(0.06))
    }

    private var header: some View {
        HStack(spacing: 8) {
            SearchField(text: $query, placeholder: "搜索验证码", autofocus: true)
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
            .help("管理全部验证码")
        }
        .padding(.horizontal, 12)
        .frame(height: 50)
    }

    @ViewBuilder
    private var content: some View {
        if store.entries.isEmpty {
            emptyState
        } else if filteredEntries.isEmpty {
            VStack(spacing: 8) {
                Spacer()
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 24, weight: .light))
                    .foregroundStyle(.tertiary)
                Text("未找到匹配的验证码")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView(.vertical, showsIndicators: true) {
                LazyVStack(spacing: 0) {
                    ForEach(filteredEntries) { entry in
                        QuickRow(
                            entry: entry,
                            copied: copiedID == entry.id,
                            onCopy: { copy(entry) }
                        )
                        if entry.id != filteredEntries.last?.id {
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
            Text("还没有验证码")
                .font(.system(size: 14, weight: .semibold))
            Text("在管理窗口中扫码、导入或手动添加")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Button("打开管理窗口", action: onOpenManage)
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .padding(.top, 4)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var footer: some View {
        HStack(spacing: 5) {
            if store.entries.isEmpty {
                Text("数据仅保存在本机")
            } else if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Menu {
                    ForEach(AppSettings.quickPanelLimitOptions, id: \.self) { count in
                        Button {
                            quickPanelLimit = count
                        } label: {
                            if effectiveLimit == count {
                                Label("\(count) 个", systemImage: "checkmark")
                            } else {
                                Text("\(count) 个")
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 3) {
                        Text("最近使用 · \(filteredEntries.count) 个")
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 7, weight: .bold))
                    }
                    .foregroundStyle(.secondary)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("调整快捷面板显示数量（5–30）")
            } else {
                Text("搜索结果 · \(filteredEntries.count) 个")
            }
            Spacer()
            if !store.entries.isEmpty {
                Button("管理全部验证", action: onOpenManage)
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
        guard copiedID == nil, let result = entry.currentCode else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(result.code, forType: .string)
        copiedID = entry.id
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            store.touch(id: entry.id)
            onClose()
        }
    }
}

private struct QuickRow: View {
    let entry: Entry
    let copied: Bool
    let onCopy: () -> Void

    @State private var hovering = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let result = entry.code(at: context.date)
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

                VStack(alignment: .trailing, spacing: 6) {
                    Text(copied ? "已复制" : (result.map { TOTP.format($0.code) } ?? "------"))
                        .font(.system(size: 18, weight: .semibold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(copied ? Color.green : Color.primary)
                        .lineLimit(1)
                    HStack(spacing: 6) {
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
            }
            .padding(.horizontal, 16)
            .frame(height: 48)
            .contentShape(Rectangle())
            .background(hovering ? Color.primary.opacity(0.045) : Color.clear)
            .onHover { hovering = $0 }
            .onTapGesture(perform: onCopy)
            .help("点击复制验证码")
            .animation(.easeOut(duration: 0.15), value: copied)
        }
    }
}
