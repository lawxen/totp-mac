import TotpCore
import SwiftUI

struct AddEntrySheet: View {
    @ObservedObject var store: EntryStore
    var onAdded: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var issuer = ""
    @State private var account = ""
    @State private var secret = ""
    @State private var algorithm = "SHA1"
    @State private var digits = 6
    @State private var period = "30"
    @State private var showSecret = false
    @State private var errorMessage: String?
    @FocusState private var issuerFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L10n.t("添加验证码"))
                .font(.system(size: 17, weight: .semibold))
            Text(L10n.t("手工填写 Base32 密钥；也可以回到管理窗口导入。"))
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .padding(.top, 4)
                .padding(.bottom, 18)

            labeledField(L10n.t("发行方")) {
                TextField("GitHub", text: $issuer)
                    .focused($issuerFocused)
            }

            labeledField(L10n.t("账户")) {
                TextField("you@example.com", text: $account)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.t("密钥"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    Group {
                        if showSecret {
                            TextField("JBSW Y3DP EHPK 3PXP", text: $secret)
                        } else {
                            SecureField("JBSW Y3DP EHPK 3PXP", text: $secret)
                        }
                    }
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12, design: .monospaced))
                    Button(showSecret ? L10n.t("隐藏") : L10n.t("显示")) {
                        showSecret.toggle()
                    }
                    .buttonStyle(.borderless)
                    .font(.system(size: 11))
                }
                Text(L10n.t("通常是 16 或 32 位 Base32 字符，空格会被忽略。"))
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
            }
            .padding(.bottom, 14)

            HStack(alignment: .bottom, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(L10n.t("算法"))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                    Picker("", selection: $algorithm) {
                        Text("SHA1").tag("SHA1")
                        Text("SHA256").tag("SHA256")
                        Text("SHA512").tag("SHA512")
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: 112)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(L10n.t("位数"))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                    Picker("", selection: $digits) {
                        Text(L10n.t("6 位")).tag(6)
                        Text(L10n.t("8 位")).tag(8)
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: 84)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(L10n.t("周期（秒）"))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                    TextField("30", text: $period)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 82)
                }

                Spacer()
            }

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
                Button(L10n.t("添加")) {
                    add()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(secret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(.top, 22)
        }
        .padding(24)
        .frame(width: 500)
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                issuerFocused = true
            }
        }
    }

    private func labeledField<Content: View>(
        _ label: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
            content()
                .textFieldStyle(.roundedBorder)
        }
        .padding(.bottom, 12)
    }

    private func add() {
        errorMessage = nil
        guard let periodValue = Int(period.trimmingCharacters(in: .whitespaces)),
              (5 ... 300).contains(periodValue) else {
            errorMessage = L10n.t("周期必须是 5 到 300 之间的整数")
            return
        }
        do {
            try store.add(
                issuer: issuer,
                account: account,
                secret: secret,
                algorithm: algorithm,
                digits: digits,
                period: periodValue
            )
            onAdded(L10n.t("已添加"))
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
