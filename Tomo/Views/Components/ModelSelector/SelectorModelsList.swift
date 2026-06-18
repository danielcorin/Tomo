import SwiftUI

struct SelectorModelsList: View {
    let filteredProviders: [(Provider, [String])]
    @Binding var selectedIndex: Int
    let onModelSelected: (Provider, String) -> Void
    @EnvironmentObject private var providerManager: ProviderConfigurationManager

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(filteredProviders.enumerated()), id: \.element.0.id) { providerIndex, providerData in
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
                proxy.scrollTo("model-\(newIndex)", anchor: UnitPoint.center)
            }
        }
    }

    private func scrollToCurrentSelection(proxy: ScrollViewProxy) {
        let currentIndex = findCurrentlySelectedModelIndex()
        if currentIndex > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + DesignSystem.Duration.hover.value) {
                proxy.scrollTo("model-\(currentIndex)", anchor: UnitPoint.center)
            }
        }
    }

    private func findCurrentlySelectedModelIndex() -> Int {
        guard let selectedProviderId = providerManager.selectedProviderId,
              let selectedProvider = providerManager.providers.first(where: { $0.id == selectedProviderId })
        else {
            return 0
        }
        return ModelSelectorIndexing.currentlySelectedModelIndex(
            in: filteredProviders,
            selectedProviderId: selectedProviderId,
            selectedModel: selectedProvider.selectedModel
        )
    }

    private func getGlobalIndex(for targetProvider: Provider, model targetModel: String) -> Int {
        let allModels = ModelSelectorIndexing.flattenedModels(from: filteredProviders)
        for (index, (provider, model)) in allModels.enumerated() {
            if provider.id == targetProvider.id && model == targetModel {
                return index
            }
        }
        return 0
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
