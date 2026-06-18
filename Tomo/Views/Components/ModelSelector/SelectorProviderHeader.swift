import SwiftUI

struct SelectorProviderHeader: View {
    let provider: Provider
    let providerIndex: Int
    @EnvironmentObject private var providerManager: ProviderConfigurationManager

    var body: some View {
        HStack {
            Text(provider.name)
                .font(DesignSystem.Typography.headline.value)
                .fontWeight(.semibold)
                .foregroundColor(DesignSystem.Colors.textPrimary)

            if provider.isCustom {
                Text("Custom")
                    .font(.caption)
                    .padding(.horizontal, DesignSystem.Spacing.xs.value)
                    .padding(.vertical, DesignSystem.Spacing.tiny.value)
                    .background(.secondary.opacity(DesignSystem.Opacity.light))
                    .clipShape(Capsule())
            }

            if provider.id == providerManager.selectedProviderId {
                Text("Active")
                    .font(.caption)
                    .padding(.horizontal, DesignSystem.Spacing.xs.value)
                    .padding(.vertical, DesignSystem.Spacing.tiny.value)
                    .background(.green.opacity(DesignSystem.Opacity.medium))
                    .foregroundColor(.primary)
                    .clipShape(Capsule())
            }

            Spacer()
        }
        .padding(.top, providerIndex == 0 ? 0 : DesignSystem.Spacing.medium.value)
        .padding(.bottom, DesignSystem.Spacing.xs.value)
    }
}
