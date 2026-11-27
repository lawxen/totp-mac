import Foundation

enum AppSettings {
    static let quickPanelLimitKey = "quickPanelLimit"
    static let defaultQuickPanelLimit = 15
    static let quickPanelLimitOptions = [5, 10, 15, 20, 25, 30]
    static let quickPanelLimitRange = 5 ... 30

    static func clamp(_ value: Int) -> Int {
        min(quickPanelLimitRange.upperBound, max(quickPanelLimitRange.lowerBound, value))
    }

    static var quickPanelLimit: Int {
        let stored = UserDefaults.standard.integer(forKey: quickPanelLimitKey)
        guard stored > 0 else { return defaultQuickPanelLimit }
        return clamp(stored)
    }
}
