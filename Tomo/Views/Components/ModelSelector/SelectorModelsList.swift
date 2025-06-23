import SwiftUI

struct SelectorModelsList: View {
    let filteredProviders: [(Provider, [String])]
    @Binding var selectedIndex: Int
    let onModelSelected: (Provider, String) -> Void
    @EnvironmentObject private var providerManager: ProviderConfigurationManager

    private var allFilteredModels: [(Provider, String)] {
        var allModels: [(Provider, String)] = []
        for (provider, models) in filteredProviders {
            for model in models {
                allModels.append((provider, model))
            }
        }
        return allModels
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(filteredProviders.enumerated()), id: \.offset) { providerIndex, providerData in
                        let (provider, models) = providerData
                        SelectorProviderSection(
                            provider: provider,
                            models: models,
                            providerIndex: providerIndex,
                            selectedIndex: selectedIndex,
                            filteredProviders: filteredProviders,
                            onModelSelected: { provider, model in
                                let globalIndex = getGlobalIndex(for: provider, model: model)
                                selectedIndex = globalIndex
                                onModelSelected(provider, model)
                            }
                        )
                    }
                }
                .padding(.horizontal, DesignSystem.Spacing.medium.value)
                .padding(.bottom, DesignSystem.Spacing.medium.value)
                .padding(.top, DesignSystem.Spacing.small.value)
            }
            .scrollIndicators(.hidden)
            .onAppear {
                scrollToCurrentSelection(proxy: proxy)
            }
            .onChange(of: selectedIndex) { _, newIndex in
                withAnimation(.easeInOut(duration: DesignSystem.Duration.hover.value)) {
                    proxy.scrollTo("model-\(newIndex)", anchor: UnitPoint.center)
                }
            }
        }
    }

    private func scrollToCurrentSelection(proxy: ScrollViewProxy) {
        let currentIndex = findCurrentlySelectedModelIndex()
        if currentIndex > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + DesignSystem.Duration.hover.value) {
                withAnimation(.easeInOut(duration: DesignSystem.Duration.standard.value)) {
                    proxy.scrollTo("model-\(currentIndex)", anchor: UnitPoint.center)
                }
            }
        }
    }

    private func findCurrentlySelectedModelIndex() -> Int {
        guard let selectedProviderId = providerManager.selectedProviderId,
              let selectedProvider = providerManager.providers.first(where: { $0.id == selectedProviderId }),
              let selectedModel = selectedProvider.selectedModel else {
            return 0
        }

        let allModels = allFilteredModels
        for (index, (provider, model)) in allModels.enumerated() {
            if provider.id == selectedProviderId && model == selectedModel {
                return index
            }
        }
        return 0
    }

    private func getGlobalIndex(for targetProvider: Provider, model targetModel: String) -> Int {
        var index = 0
        for (provider, models) in filteredProviders {
            if provider.id == targetProvider.id {
                for model in models {
                    if model == targetModel {
                        return index
                    }
                    index += 1
                }
                break
            } else {
                index += models.count
            }
        }
        return index
    }
}

struct SelectorProviderSection: View {
    let provider: Provider
    let models: [String]
    let providerIndex: Int
    let selectedIndex: Int
    let filteredProviders: [(Provider, [String])]
    let onModelSelected: (Provider, String) -> Void
    @EnvironmentObject private var providerManager: ProviderConfigurationManager

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.xs.value) {
            SelectorProviderHeader(
                provider: provider,
                providerIndex: providerIndex
            )

            ForEach(Array(models.enumerated()), id: \.offset) { modelIndex, model in
                let globalIndex = getGlobalIndex(providerIndex: providerIndex, modelIndex: modelIndex)

                SelectorModelRow(
                    provider: provider,
                    model: model,
                    isSelected: globalIndex == selectedIndex
                )
                .id("model-\(globalIndex)")
                .onTapGesture {
                    onModelSelected(provider, model)
                }
            }
        }
    }

    private func getGlobalIndex(providerIndex: Int, modelIndex: Int) -> Int {
        var index = 0
        for i in 0..<providerIndex {
            index += filteredProviders[i].1.count
        }
        return index + modelIndex
    }
}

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

#Preview {
    SelectorModelsList(
        filteredProviders: [],
        selectedIndex: .constant(0),
        onModelSelected: { _, _ in }
    )
    .environmentObject(ProviderConfigurationManager.shared)
}
