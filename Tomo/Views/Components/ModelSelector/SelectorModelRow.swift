import SwiftUI

struct SelectorModelRow: View {
    let provider: Provider
    let model: String
    let isSelected: Bool
    @State private var isHovered = false
    @EnvironmentObject private var providerManager: ProviderConfigurationManager

    var body: some View {
        HStack {
            Text(model)
                .font(DesignSystem.Typography.body.value)
                .foregroundColor(DesignSystem.Colors.textPrimary)

            Spacer()

            if provider.selectedModel == model && provider.id == providerManager.selectedProviderId {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(.accentColor)
                    .font(.system(size: DesignSystem.Size.iconMedium))
            }
        }
        .padding(.horizontal, DesignSystem.Spacing.medium.value)
        .padding(.vertical, DesignSystem.Spacing.small.value)
        .background(
            RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.value)
                .fill(backgroundFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.value)
                .stroke(borderColor, lineWidth: DesignSystem.Layout.defaultStrokeWidth)
        )
        .contentShape(Rectangle())
        .onHover { hovering in
            withAnimation(.easeInOut(duration: DesignSystem.Duration.hover.value)) {
                isHovered = hovering
            }
        }
    }

    private var backgroundFill: Color {
        if isSelected {
            return Color.accentColor.opacity(DesignSystem.Opacity.light)
        } else if isHovered {
            return Color.accentColor.opacity(DesignSystem.Opacity.ultraLight)
        } else {
            return Color.clear
        }
    }

    private var borderColor: Color {
        if isSelected {
            return Color.accentColor
        } else if isHovered {
            return Color.accentColor.opacity(DesignSystem.Opacity.medium)
        } else {
            return Color.clear
        }
    }
}
