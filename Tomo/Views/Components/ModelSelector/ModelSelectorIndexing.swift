import SwiftUI

enum ModelSelectorIndexing {
    static func flattenedModels(from filteredProviders: [(Provider, [String])]) -> [(Provider, String)] {
        filteredProviders.flatMap { provider, models in
            models.map { (provider, $0) }
        }
    }

    static func currentlySelectedModelIndex(
        in filteredProviders: [(Provider, [String])],
        selectedProviderId: UUID?,
        selectedModel: String?
    ) -> Int {
        guard let selectedProviderId, let selectedModel else { return 0 }
        let allModels = flattenedModels(from: filteredProviders)
        for (index, (provider, model)) in allModels.enumerated() {
            if provider.id == selectedProviderId && model == selectedModel {
                return index
            }
        }
        return 0
    }

    static func globalIndex(
        for providerIndex: Int,
        modelIndex: Int,
        in filteredProviders: [(Provider, [String])]
    ) -> Int {
        var index = 0
        for i in 0 ..< providerIndex {
            index += filteredProviders[i].1.count
        }
        return index + modelIndex
    }
}
