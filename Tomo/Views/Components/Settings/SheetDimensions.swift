import SwiftUI

// Define preferred sheet dimensions
struct SheetDimensions {
    static let width: CGFloat = 500
    static let height: CGFloat = 600
    static let contentPadding: CGFloat = DesignSystem.Spacing.large.rawValue
    static let minContentWidth: CGFloat = 240 // Ensures content fits in the 280px min window width
    static let maxContentWidth: CGFloat = 500 // Prevents overly wide content
}
