import AppKit
import SwiftUI

struct SearchField: View {
    @Binding var text: String
    var placeholder: String
    var autofocus: Bool = false
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
                .focused($isFocused)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 9)
        .frame(height: 30)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color.primary.opacity(0.055))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(
                    isFocused ? Color.accentColor.opacity(0.55) : Color.primary.opacity(0.07),
                    lineWidth: 1
                )
        )
        .onAppear {
            guard autofocus else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                isFocused = true
            }
        }
    }
}

struct CountdownBar: View {
    let remaining: Int
    let period: Int
    var width: CGFloat = 64

    private var fraction: Double {
        guard period > 0 else { return 0 }
        return max(0, min(1, Double(remaining) / Double(period)))
    }

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule()
                .fill(Color.primary.opacity(0.08))
            Capsule()
                .fill(remaining <= 5 ? Color.orange : Color.accentColor)
                .frame(width: width * fraction)
        }
        .frame(width: width, height: 3)
        .animation(.linear(duration: 1), value: remaining)
    }
}

struct AppGlyph: View {
    var size: CGFloat = 16

    var body: some View {
        Image(systemName: "lock.shield.fill")
            .font(.system(size: size * 0.6, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size * 1.45, height: size * 1.45)
            .background(
                RoundedRectangle(cornerRadius: size * 0.4, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.13, green: 0.74, blue: 0.74),
                                Color(red: 0.03, green: 0.42, blue: 0.95)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
    }
}

struct ToastView: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .background(Capsule().fill(Color.black.opacity(0.8)))
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.08)))
            .shadow(color: .black.opacity(0.25), radius: 10, y: 4)
            .padding(.bottom, 18)
    }
}
