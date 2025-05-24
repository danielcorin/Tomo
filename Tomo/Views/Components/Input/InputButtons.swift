import SwiftUI

struct ClearButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            SystemImage(
                "xmark.circle.fill",
                size: DesignSystem.Size.iconMedium,
                color: DesignSystem.Colors.textSecondary
            )
        }
        .buttonStyle(.plain)
        .modifier(HoverEffectModifier())
    }
}

struct ToggleVisibilityButton: View {
    @Binding var isVisible: Bool

    var body: some View {
        Button(action: { isVisible.toggle() }) {
            SystemImage(
                isVisible ? "eye.slash" : "eye",
                size: DesignSystem.Size.iconMedium,
                color: DesignSystem.Colors.textSecondary
            )
        }
        .buttonStyle(.plain)
        .modifier(HoverEffectModifier())
    }
}
