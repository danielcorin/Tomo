import SwiftUI

struct EffortPicker: View {
    @EnvironmentObject private var providerManager: ProviderConfigurationManager
    @State private var isHovered = false
    @ObservedObject private var effortSupport = ModelEffortSupport.shared

    var body: some View {
        if let provider = providerManager.selectedProvider,
           let model = provider.selectedModel {
            let levels = ModelEffortSupport.levels(baseURL: provider.baseURL, model: model)
            if !levels.isEmpty {
                HStack {
                    Menu {
                        effortOption(nil, provider: provider, model: model)
                        Divider()
                        ForEach(levels, id: \.self) { effort in
                            effortOption(effort, provider: provider, model: model)
                        }
                    } label: {
                        // AppKit flattens Menu labels; use one text value so the level survives.
                        Text("Effort: " + (provider.effort(for: model)?.label ?? "Default"))
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.visible)
                    .controlSize(.small)
                    .font(DesignSystem.Typography.caption.value)
                    .foregroundStyle(isHovered ? DesignSystem.Colors.textPrimary : DesignSystem.Colors.textSecondary)
                    .fixedSize()
                    .padding(.horizontal, DesignSystem.Spacing.base.value)
                    .frame(height: DesignSystem.Size.buttonControl)
                    .background(
                        RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.value)
                            .fill(isHovered ? DesignSystem.Colors.background : .clear)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.value)
                            .stroke(
                                DesignSystem.Colors.textSecondary.opacity(isHovered ? 0.2 : 0.1),
                                lineWidth: DesignSystem.Layout.defaultStrokeWidth
                            )
                    )
                    .contentShape(RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.value))
                    .withHoverEffectAndCursor($isHovered)
                    .animate(DesignSystem.Duration.hover, value: isHovered)
                    .help("Higher effort can improve complex answers and use more time and tokens. Default uses the model's own settings. ⌘E shows or hides this control.")
                    .accessibilityLabel("Effort")
                    .accessibilityValue(provider.effort(for: model)?.label ?? "Default")
                    .accessibilityIdentifier("reasoningEffortPicker")
                    Spacer()
                }
                .padding(.bottom, DesignSystem.Spacing.small.value)
            }
        }
    }

    private func effortOption(_ effort: ReasoningEffort?, provider: Provider, model: String) -> some View {
        let isSelected = provider.effort(for: model) == effort
        let title = effort?.label ?? "Default"
        return Button {
            providerManager.selectEffort(effort, providerID: provider.id, model: model)
        } label: {
            if isSelected {
                Label(title, systemImage: "checkmark")
            } else {
                Text(title)
            }
        }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
