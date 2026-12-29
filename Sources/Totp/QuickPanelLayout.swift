import CoreGraphics

enum QuickPanelLayout {
    static let width: CGFloat = 380

    /// Computes the popover height from the visible row count. Keep this in
    /// sync with the SwiftUI row (48), dividers (1), header (50), footer (38)
    /// and list vertical padding (12).
    static func height(rowCount: Int, availableHeight: CGFloat) -> CGFloat {
        let desired: CGFloat
        let minimum: CGFloat
        if rowCount == 0 {
            desired = 520
            minimum = 520
        } else {
            // 50 header + 38 footer + two dividers + 12 list padding
            // + rows * 48 + (rows - 1) row dividers.
            desired = 101 + CGFloat(rowCount) * 49
            minimum = 280
        }
        let available = max(320, availableHeight)
        return min(max(desired, minimum), available)
    }
}
