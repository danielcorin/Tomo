import SwiftUI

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

            ForEach(Array(models.enumerated()), id: \.element) { modelIndex, model in
                let globalIndex = ModelSelectorIndexing.globalIndex(
                    for: providerIndex,
                    modelIndex: modelIndex,
                    in: filteredProviders
                )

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
}
