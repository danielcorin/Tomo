import SwiftUI

struct ClearButton: View {
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            SystemImage(
                "xmark.circle.fill",
                size: DesignSystem.Size.iconMedium,
                color: isHovered ? DesignSystem.Colors.textPrimary : DesignSystem.Colors.textSecondary
            )
        }
        .buttonStyle(.plain)
        .withHoverEffectAndCursor($isHovered)
    }
}

struct ToggleVisibilityButton: View {
    @Binding var isVisible: Bool
    @State private var isHovered = false

    var body: some View {
        Button(action: { isVisible.toggle() }) {
            SystemImage(
                isVisible ? "eye.slash" : "eye",
                size: DesignSystem.Size.iconMedium,
                color: isHovered ? DesignSystem.Colors.textPrimary : DesignSystem.Colors.textSecondary
            )
        }
        .buttonStyle(.plain)
        .withHoverEffectAndCursor($isHovered)
    }
}
