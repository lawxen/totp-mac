import TotpCore
import SwiftUI

struct EditEntrySheet: View {
    @ObservedObject var store: EntryStore
    let entry: Entry
    var onSaved: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var issuer: String
    @State private var account: String
    @State private var errorMessage: String?
    @FocusState private var issuerFocused: Bool

    init(store: EntryStore, entry: Entry, onSaved: @escaping (String) -> Void) {
        self.store = store
        self.entry = entry
        self.onSaved = onSaved
        _issuer = State(initialValue: entry.issuer)
        _account = State(initialValue: entry.account)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L10n.t("编辑验证码"))
                .font(.system(size: 17, weight: .semibold))
            Text(entry.metadataText)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .padding(.top, 4)
                .padding(.bottom, 18)

            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.t("发行方"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                TextField("GitHub", text: $issuer)
                    .textFieldStyle(.roundedBorder)
                    .focused($issuerFocused)
            }
            .padding(.bottom, 12)

            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.t("账户"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                TextField("you@example.com", text: $account)
                    .textFieldStyle(.roundedBorder)
            }

            Text(L10n.t("密钥、算法、位数和周期不会随名称修改。"))
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
                .padding(.top, 10)

            if let errorMessage {
                Text(errorMessage)
                    .font(.system(size: 11))
                    .foregroundStyle(.red)
                    .padding(.top, 10)
            }

            HStack {
                Spacer()
                Button(L10n.t("取消")) {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                Button(L10n.t("保存")) {
                    save()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
            .padding(.top, 22)
        }
        .padding(24)
        .frame(width: 440)
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                issuerFocused = true
            }
        }
    }

    private func save() {
        errorMessage = nil
        do {
            try store.update(id: entry.id, issuer: issuer, account: account)
            onSaved(L10n.t("已保存"))
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
