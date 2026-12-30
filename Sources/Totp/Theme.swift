import AppKit
import SwiftUI

/// Brings the management window back after a system dialog (for example the
/// camera permission prompt) or sheet dismissal leaves the accessory app
/// inactive behind other windows.
@discardableResult
func bringManageWindowToFront() -> Bool {
    if NSApp.isActive && !NSApp.isHidden { return true }
    guard let window = NSApp.windows.first(where: { $0.title == "totp" }) else { return false }
    if NSApp.isHidden {
        NSApp.unhide(nil)
    }
    NSApp.activate(ignoringOtherApps: true)
    window.orderFrontRegardless()
    if let sheet = window.attachedSheet {
        sheet.makeKeyAndOrderFront(nil)
    } else {
        window.makeKeyAndOrderFront(nil)
    }
    return NSApp.isActive
}

private final class FocusRetryState {
    var finished = false
}

/// The system permission dialog can restore the previously active app after
/// closing; retry until activation succeeds, then stop so we never steal
/// focus later if the user switches to another app.
func bringManageWindowToFrontAfterSystemPrompt() {
    let state = FocusRetryState()
    for delay in [0.0, 0.1, 0.2, 0.35, 0.5, 0.8, 1.2] {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            guard !state.finished else { return }
            if bringManageWindowToFront() {
                state.finished = true
            }
        }
    }
}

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
