import Foundation
import SwiftUI

enum ProviderError: Error, LocalizedError {
    case duplicateProviderName(String)
    case providerNotFound(UUID)

    var errorDescription: String? {
        switch self {
        case let .duplicateProviderName(name):
            return "A provider with the name '\(name)' already exists. Please choose a unique name."
        case let .providerNotFound(id):
            return "No provider was found with the identifier \(id.uuidString)."
        }
    }
}

@MainActor
class ProviderConfigurationManager: ObservableObject {
    @Published var providers: [Provider] = []
    @Published var selectedProviderId: UUID?

    private let userDefaults = UserDefaults.standard
    private let providersKey = "tomo.providers"
    private let selectedProviderKey = "tomo.selectedProvider"

    static let shared = ProviderConfigurationManager()

    private init() {
        loadProviders()
    }

    var selectedProvider: Provider? {
        guard let selectedProviderId = selectedProviderId else { return nil }
        return providers.first { $0.id == selectedProviderId }
    }

    func loadProviders() {
        if let data = userDefaults.data(forKey: providersKey),
           let decodedProviders = try? JSONDecoder().decode([Provider].self, from: data)
        {
            providers = decodedProviders
        } else {
            providers = []
        }

        if let selectedIdString = userDefaults.string(forKey: selectedProviderKey),
           let selectedId = UUID(uuidString: selectedIdString)
        {
            selectedProviderId = selectedId
        }
    }

    func saveProviders() {
        if let data = try? JSONEncoder().encode(providers) {
            userDefaults.set(data, forKey: providersKey)
        }

        if let selectedProviderId = selectedProviderId {
            userDefaults.set(selectedProviderId.uuidString, forKey: selectedProviderKey)
        } else {
            userDefaults.removeObject(forKey: selectedProviderKey)
        }
    }

    func addProvider(_ provider: Provider, apiKey: String) throws {
        // Check if provider name already exists
        let existingProviderWithSameName = providers.first { existingProvider in
            existingProvider.name == provider.name
        }
        if existingProviderWithSameName != nil {
            throw ProviderError.duplicateProviderName(provider.name)
        }

        try KeychainService.saveProviderApiKey(for: provider.id, apiKey: apiKey)

        // Check if this is the first provider being added
        let isFirstProvider = providers.isEmpty

        providers.append(provider)

        // Automatically select the first provider or if no provider is currently selected
        if isFirstProvider || selectedProviderId == nil {
            selectedProviderId = provider.id
        }

        saveProviders()
        reloadOpenAIService()
    }

    func updateProvider(_ provider: Provider, apiKey: String? = nil) throws {
        guard let index = providers.firstIndex(where: { $0.id == provider.id }) else {
            throw ProviderError.providerNotFound(provider.id)
        }

        if providers.contains(where: { $0.id != provider.id && $0.name == provider.name }) {
            throw ProviderError.duplicateProviderName(provider.name)
        }

        if let apiKey = apiKey {
            try KeychainService.saveProviderApiKey(for: provider.id, apiKey: apiKey)
        }

        providers[index] = provider
        saveProviders()
        reloadOpenAIService()
    }

    func deleteProvider(_ provider: Provider) throws {
        try KeychainService.deleteProviderApiKey(for: provider.id)

        // Also clean up any legacy name-based keychain entry
        try? KeychainService.deleteLegacyProviderApiKey(for: provider.name)

        providers.removeAll { $0.id == provider.id }

        if selectedProviderId == provider.id {
            selectedProviderId = providers.first?.id
        }

        saveProviders()
        reloadOpenAIService()
    }

    func selectProvider(_ provider: Provider) {
        selectedProviderId = provider.id
        saveProviders()
        reloadOpenAIService()
    }

    func deselectProvider() {
        selectedProviderId = nil
        userDefaults.removeObject(forKey: selectedProviderKey)
        reloadOpenAIService()
    }

    nonisolated func getApiKey(for provider: Provider) -> String? {
        if let key = try? KeychainService.retrieveProviderApiKey(for: provider.id) {
            return key
        }

        guard let legacyKey = try? KeychainService.retrieveLegacyProviderApiKey(for: provider.name) else {
            return nil
        }

        try? KeychainService.saveProviderApiKey(for: provider.id, apiKey: legacyKey)
        try? KeychainService.deleteLegacyProviderApiKey(for: provider.name)

        return legacyKey
    }

    func addModelToProvider(_ providerId: UUID, model: String) {
        guard let index = providers.firstIndex(where: { $0.id == providerId }) else { return }

        if !providers[index].models.contains(model) {
            providers[index].models.append(model)
            saveProviders()
        }
    }

    func removeModelFromProvider(_ providerId: UUID, model: String) {
        guard let index = providers.firstIndex(where: { $0.id == providerId }) else { return }

        providers[index].models.removeAll { $0 == model }

        if providers[index].selectedModel == model {
            providers[index].selectedModel = providers[index].models.first
        }

        saveProviders()
    }

    func selectModelForProvider(_ providerId: UUID, model: String) {
        guard let index = providers.firstIndex(where: { $0.id == providerId }) else { return }

        providers[index].selectedModel = model
        saveProviders()
        reloadOpenAIService()
    }

    private func reloadOpenAIService() {
        OpenAIService.shared().reload()
    }

    nonisolated func getCurrentConfiguration() -> (apiKey: String?, baseURL: String?, model: String?) {
        let selectedIdString = UserDefaults.standard.string(forKey: selectedProviderKey)
        guard let selectedIdString = selectedIdString,
              let selectedId = UUID(uuidString: selectedIdString)
        else {
            return (nil, nil, nil)
        }

        guard let data = UserDefaults.standard.data(forKey: providersKey),
              let providers = try? JSONDecoder().decode([Provider].self, from: data),
              let selectedProvider = providers.first(where: { $0.id == selectedId })
        else {
            return (nil, nil, nil)
        }

        let apiKey = getApiKey(for: selectedProvider)
        let baseURL = selectedProvider.baseURL
        let model = selectedProvider.selectedModel

        return (apiKey, baseURL, model)
    }

    func isProviderTypeConfigured(_ providerName: String) -> Bool {
        return providers.contains { provider in
            !provider.isCustom && provider.name == providerName
        }
    }

    func suggestUniqueName(for baseName: String) -> String {
        let existingNames = providers.map { $0.name }

        if !existingNames.contains(baseName) {
            return baseName
        }

        var counter = 2
        var suggestedName = "\(baseName) \(counter)"

        while existingNames.contains(suggestedName) {
            counter += 1
            suggestedName = "\(baseName) \(counter)"
        }

        return suggestedName
    }
}
