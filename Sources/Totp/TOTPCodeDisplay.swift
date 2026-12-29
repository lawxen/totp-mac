import Combine
import Foundation
import SwiftUI
import TotpCore

/// A single wall-clock-aligned ticker shared by every row in a panel, so all
/// codes and countdowns flip on the same second boundary.
final class SecondClock: ObservableObject {
    @Published private(set) var now = Date()
    private var timer: Timer?

    init() {
        start()
    }

    func start() {
        guard timer == nil else { return }
        let current = Date()
        now = current
        let fractional = current.timeIntervalSince1970.truncatingRemainder(dividingBy: 1)
        let delay = fractional <= 0 ? 1 : max(0.01, 1 - fractional)
        let timer = Timer(
            fire: current.addingTimeInterval(delay),
            interval: 1,
            repeats: true
        ) { [weak self] _ in
            self?.now = Date()
        }
        timer.tolerance = 0.05
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    deinit {
        timer?.invalidate()
    }
}

final class EntryTOTPGenerator: ObservableObject {
    private let cache: TOTPCodeCache

    init(entry: Entry) {
        cache = TOTPCodeCache(entry: entry)
    }

    func result(at date: Date) -> TOTPResult? {
        cache.result(at: date)
    }
}

/// Code, countdown bar and remaining seconds for one entry. Only this view
/// observes the per-second clock; row metadata, buttons and hover state stay
/// outside so they are not refreshed every second.
struct TOTPCodeDisplay: View {
    let entry: Entry
    @ObservedObject var clock: SecondClock
    var copied: Bool = false
    var fontSize: CGFloat = 18
    var frameWidth: CGFloat?

    @StateObject private var generator: EntryTOTPGenerator

    init(
        entry: Entry,
        clock: SecondClock,
        copied: Bool = false,
        fontSize: CGFloat = 18,
        frameWidth: CGFloat? = nil
    ) {
        self.entry = entry
        self.clock = clock
        self.copied = copied
        self.fontSize = fontSize
        self.frameWidth = frameWidth
        _generator = StateObject(wrappedValue: EntryTOTPGenerator(entry: entry))
    }

    var body: some View {
        let result = generator.result(at: clock.now)
        VStack(alignment: .trailing, spacing: 6) {
            Text(copied ? "已复制" : (result.map { TOTP.format($0.code) } ?? "------"))
                .font(.system(size: fontSize, weight: .semibold, design: .monospaced))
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
        .frame(width: frameWidth, alignment: .trailing)
    }
}
