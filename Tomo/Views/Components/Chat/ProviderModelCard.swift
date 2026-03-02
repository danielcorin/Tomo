import SwiftUI

struct ProviderModelCard: View {
    let provider: Provider
    let colorScheme: ColorScheme
    let onTap: () -> Void

    @State private var isHovered = false
    @State private var disableFrostedGlass = AppConfig.isFrostedGlassDisabled

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.small.rawValue) {
            HStack {
                Text("Provider:")
                    .foregroundColor(DesignSystem.Colors.textSecondary)
                    .frame(width: 60, alignment: .leading)
                Text(provider.name)
                    .fontWeight(.medium)
                    .foregroundColor(DesignSystem.Colors.textPrimary)
                Spacer()
            }
            .font(DesignSystem.Typography.body)

            if let selectedModel = provider.selectedModel {
                HStack {
                    Text("Model:")
                        .foregroundColor(DesignSystem.Colors.textSecondary)
                        .frame(width: 60, alignment: .leading)
                    Text(selectedModel)
                        .fontWeight(.medium)
                        .foregroundColor(DesignSystem.Colors.textPrimary)
                    Spacer()
                }
                .font(DesignSystem.Typography.body)
            }
        }
        .padding(DesignSystem.Spacing.standard.rawValue)
        .background(
            RoundedRectangle(cornerRadius: DesignSystem.Radius.large.rawValue)
                .fill(backgroundMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DesignSystem.Radius.large.rawValue)
                .stroke(DesignSystem.Colors.textSecondary.opacity(isHovered ? 0.4 : 0.2), lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.2)) {
                isHovered = hovering
            }
            if hovering {
                NSCursor.pointingHand.push()
            } else {
                NSCursor.pop()
            }
        }
        .onTapGesture {
            onTap()
        }
        .onReceive(NotificationCenter.default.publisher(for: .opacitySettingsChanged)) { _ in
            disableFrostedGlass = AppConfig.isFrostedGlassDisabled
        }
    }

    private var backgroundMaterial: AnyShapeStyle {
        if disableFrostedGlass {
            return AnyShapeStyle(colorScheme == .dark ?
                Color.black.opacity(isHovered ? 0.4 : 0.3) :
                Color.white.opacity(isHovered ? 0.9 : 0.8)
            )
        } else {
            return AnyShapeStyle(Material.ultraThinMaterial)
        }
    }
}
