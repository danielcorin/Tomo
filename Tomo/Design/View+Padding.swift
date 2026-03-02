import SwiftUI

extension View {
    func padding(_ size: DesignSystem.Spacing) -> some View {
        padding(size.rawValue)
    }

    func paddingHorizontal(_ size: DesignSystem.Spacing) -> some View {
        padding(.horizontal, size.rawValue)
    }

    func paddingVertical(_ size: DesignSystem.Spacing) -> some View {
        padding(.vertical, size.rawValue)
    }
}
