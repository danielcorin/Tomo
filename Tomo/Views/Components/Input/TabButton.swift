import SwiftUI

struct TabButton: View {
    let title: String
    let systemImage: String
    let isSelected: Bool
    let action: () -> Void

    @State private var isHovering = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Button(action: action) {
            HStack(spacing: DesignSystem.Spacing.base.rawValue) {
                Image(systemName: systemImage)
                    .font(.system(size: DesignSystem.Size.iconSmall))
                Text(title)
                    .font(DesignSystem.Typography.body)
                    .fontWeight(.regular)
            }
            .frame(width: 100)
            .padding(.vertical, DesignSystem.Spacing.medium.rawValue)
            .padding(.horizontal, DesignSystem.Spacing.large.rawValue)
            .background(
                RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.rawValue)
                    .fill(
                        isSelected ? DesignSystem.Colors.accent.opacity(0.3) :
                            isHovering ? DesignSystem.Colors.textPrimary.opacity(DesignSystem.Opacity.hoverBackground) : DesignSystem.Colors.clear
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.rawValue)
                    .stroke(
                        isSelected ? DesignSystem.Colors.accent.opacity(DesignSystem.Opacity.high) :
                            isHovering ? DesignSystem.Colors.border : DesignSystem.Colors.clear,
                        lineWidth: isSelected ? DesignSystem.Layout.highlightedStrokeWidth : DesignSystem.Layout.defaultStrokeWidth
                    )
            )
        }
        .buttonStyle(.plain)
        .contentShape(Rectangle())
        .withHoverEffectAndCursor($isHovering)
        .foregroundColor(isSelected ? DesignSystem.Colors.textPrimary : DesignSystem.Colors.textPrimary.opacity(DesignSystem.Opacity.high))
    }
}
