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

    private let userDefaults: UserDefaults
    private let saveAPIKey: (UUID, String) throws -> Void
    private let configurationDidChange: (() -> Void)?
    private let providersKey = "tomo.providers"
    private let selectedProviderKey = "tomo.selectedProvider"

    static let shared = ProviderConfigurationManager(userDefaults: .standard)

    init(
        userDefaults: UserDefaults,
        saveAPIKey: @escaping (UUID, String) throws -> Void = KeychainService.saveProviderApiKey,
        configurationDidChange: (() -> Void)? = nil
    ) {
        self.userDefaults = userDefaults
        self.saveAPIKey = saveAPIKey
        self.configurationDidChange = configurationDidChange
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

        try saveAPIKey(provider.id, apiKey)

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
            try saveAPIKey(provider.id, apiKey)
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
        providers[index].setEffort(nil, for: model)

        if providers[index].selectedModel == model {
            providers[index].selectedModel = providers[index].models.first
        }

        saveProviders()
        reloadOpenAIService()
    }

    func selectModelForProvider(_ providerId: UUID, model: String) {
        guard let index = providers.firstIndex(where: { $0.id == providerId }) else { return }

        providers[index].selectedModel = model
        saveProviders()
        reloadOpenAIService()
    }

    func selectEffort(_ effort: ReasoningEffort?, providerID: UUID, model: String) {
        guard let index = providers.firstIndex(where: { $0.id == providerID }),
              providers[index].models.contains(model)
        else { return }
        if let effort,
           !ModelEffortSupport.levels(baseURL: providers[index].baseURL, model: model).contains(effort) {
            return
        }
        providers[index].setEffort(effort, for: model)
        saveProviders()
        reloadOpenAIService()
    }

    private func reloadOpenAIService() {
        if let configurationDidChange {
            configurationDidChange()
            return
        }
        OpenAIService.shared().reload()
        Task { await refreshModelCapabilities() }
    }

    func refreshModelCapabilities() async {
        let configuration = getCurrentConfiguration()
        guard let baseURL = configuration.baseURL else { return }
        await ModelEffortSupport.refreshIfNeeded(baseURL: baseURL, apiKey: configuration.apiKey, model: configuration.model)
    }

    func getCurrentConfiguration() -> (apiKey: String?, baseURL: String?, model: String?) {
        guard let selectedProvider else { return (nil, nil, nil) }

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

    func localAPIModelIdentifiers() -> [String] {
        localAPIProviderRoutes().flatMap { route in
            let provider = route.provider
            return provider.models.map { model in
                "\(route.identifier)/\(model)"
            }
        }
    }

    func localAPIConfiguration(for modelIdentifier: String) throws -> LocalAPIProviderConfiguration {
        let requested = try LocalAPIModelIdentifier.parse(modelIdentifier)

        guard let route = localAPIProviderRoutes().first(where: {
            $0.identifier == requested.provider
        }) else {
            throw LocalAPIConfigurationError.providerNotFound(requested.provider)
        }
        let provider = route.provider

        guard provider.models.contains(requested.model) else {
            throw LocalAPIConfigurationError.modelNotConfigured(
                provider: provider.name,
                model: requested.model
            )
        }

        guard let apiKey = getApiKey(for: provider), !apiKey.isEmpty else {
            throw LocalAPIConfigurationError.missingAPIKey(provider.name)
        }

        return LocalAPIProviderConfiguration(
            providerName: provider.name,
            upstreamModel: requested.model,
            apiKey: apiKey,
            chatCompletionsURL: try LocalAPIEndpointBuilder.chatCompletionsURL(baseURL: provider.baseURL)
        )
    }

    private func localAPIProviderRoutes() -> [(identifier: String, provider: Provider)] {
        let baseIdentifiers = providers.map {
            LocalAPIModelIdentifier.providerIdentifier(for: $0.name)
        }
        let counts = Dictionary(grouping: baseIdentifiers, by: { $0 })
            .mapValues(\.count)

        return zip(providers, baseIdentifiers).map { provider, baseIdentifier in
            let identifier: String
            if counts[baseIdentifier, default: 0] > 1 {
                identifier = "\(baseIdentifier)-\(provider.id.uuidString.lowercased())"
            } else {
                identifier = baseIdentifier
            }
            return (identifier, provider)
        }
    }

    func cliProviderInfos() -> [TomoProviderInfo] {
        localAPIProviderRoutes().map { route in
            let provider = route.provider
            return TomoProviderInfo(
                id: provider.id.uuidString.lowercased(),
                identifier: route.identifier,
                name: provider.name,
                baseURL: provider.baseURL,
                isCustom: provider.isCustom,
                models: provider.models,
                selectedModel: provider.selectedModel,
                isSelected: provider.id == selectedProviderId,
                hasAPIKey: !(getApiKey(for: provider) ?? "").isEmpty
            )
        }
    }

    func cliModelInfos(query: [String] = []) -> [TomoModelInfo] {
        let terms = query.map { $0.lowercased() }.filter { !$0.isEmpty }
        return localAPIProviderRoutes().flatMap { route in
            route.provider.models.map { model in
                TomoModelInfo(
                    id: "\(route.identifier)/\(model)",
                    name: model,
                    providerID: route.provider.id.uuidString.lowercased(),
                    providerName: route.provider.name,
                    isSelected: route.provider.id == selectedProviderId &&
                        route.provider.selectedModel == model
                )
            }
        }.filter { model in
            let searchable = "\(model.id) \(model.providerName)".lowercased()
            return terms.allSatisfy(searchable.contains)
        }
    }

    func cliProvider(matching identifier: String) throws -> Provider {
        let query = identifier.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            throw CompanionError.invalidArgument("Provider identifier cannot be empty.")
        }

        if let id = UUID(uuidString: query),
           let provider = providers.first(where: { $0.id == id }) {
            return provider
        }

        let routeMatches = localAPIProviderRoutes().filter {
            $0.identifier.caseInsensitiveCompare(query) == .orderedSame
        }
        if routeMatches.count == 1, let provider = routeMatches.first?.provider {
            return provider
        }

        let nameMatches = providers.filter {
            $0.name.caseInsensitiveCompare(query) == .orderedSame
        }
        guard nameMatches.count == 1, let provider = nameMatches.first else {
            if nameMatches.count > 1 {
                throw CompanionError.invalidArgument(
                    "Provider '\(identifier)' is ambiguous; use its UUID or route identifier."
                )
            }
            throw CompanionError.invalidArgument("Provider '\(identifier)' is not configured.")
        }
        return provider
    }

    func cliResolvedModel(_ identifier: String?) throws -> TomoResolvedModel {
        if let identifier {
            let query = identifier.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !query.isEmpty else {
                throw CompanionError.invalidArgument("Model identifier cannot be empty.")
            }

            if let exact = cliModelInfos().first(where: {
                $0.id.caseInsensitiveCompare(query) == .orderedSame
            }) {
                return try resolvedModel(from: exact)
            }

            let nameMatches = cliModelInfos().filter {
                $0.name.caseInsensitiveCompare(query) == .orderedSame
            }
            if nameMatches.count == 1, let match = nameMatches.first {
                return try resolvedModel(from: match)
            }
            if nameMatches.count > 1 {
                let choices = nameMatches.map(\.id).joined(separator: ", ")
                throw CompanionError.invalidArgument(
                    "Model '\(identifier)' is ambiguous. Use one of: \(choices)."
                )
            }
            throw CompanionError.invalidArgument(
                "Model '\(identifier)' is not configured. Run 'tomo models'."
            )
        }

        guard let provider = selectedProvider,
              let model = provider.selectedModel,
              let route = localAPIProviderRoutes().first(where: { $0.provider.id == provider.id })
        else {
            throw CompanionError.invalidArgument(
                "No model is selected. Run 'tomo models select MODEL'."
            )
        }
        return try resolvedModel(from: TomoModelInfo(
            id: "\(route.identifier)/\(model)",
            name: model,
            providerID: provider.id.uuidString.lowercased(),
            providerName: provider.name,
            isSelected: true
        ))
    }

    func cliSelectModel(_ identifier: String) throws -> TomoResolvedModel {
        let resolved = try cliResolvedModel(identifier)
        selectedProviderId = resolved.provider.id
        if let index = providers.firstIndex(where: { $0.id == resolved.provider.id }) {
            providers[index].selectedModel = resolved.model
        }
        saveProviders()
        reloadOpenAIService()
        return resolved
    }

    func cliAddProvider(_ input: TomoProviderInput) throws -> Provider {
        let name = try requiredNonempty(input.name, label: "Provider name")
        let baseURL = try requiredNonempty(input.baseURL, label: "Provider base URL")
        _ = try LocalAPIEndpointBuilder.chatCompletionsURL(baseURL: baseURL)
        let models = normalizedModels(input.models ?? [])
        let selectedModel = try validatedSelectedModel(input.selectedModel, models: models)
        let provider = Provider(
            name: name,
            baseURL: baseURL,
            isCustom: input.isCustom ?? true,
            models: models,
            selectedModel: selectedModel
        )
        try addProvider(provider, apiKey: input.apiKey ?? "")
        if input.select {
            selectProvider(provider)
        }
        return provider
    }

    func cliUpdateProvider(_ input: TomoProviderInput) throws -> Provider {
        let identifier = try requiredNonempty(input.identifier, label: "Provider identifier")
        let existing = try cliProvider(matching: identifier)
        let models = normalizedModels(input.models ?? existing.models)
        let selectedModel = try validatedSelectedModel(
            input.selectedModel ?? existing.selectedModel,
            models: models
        )
        let baseURL = input.baseURL ?? existing.baseURL
        _ = try LocalAPIEndpointBuilder.chatCompletionsURL(baseURL: baseURL)
        var updated = Provider(
            id: existing.id,
            name: input.name ?? existing.name,
            baseURL: baseURL,
            isCustom: input.isCustom ?? existing.isCustom,
            models: models,
            selectedModel: selectedModel
        )
        // Metadata updates must retain preferences, including newly published effort names.
        let retainedEfforts = existing.modelEfforts?.filter { models.contains($0.key) }
        updated.modelEfforts = retainedEfforts?.isEmpty == false ? retainedEfforts : nil
        try updateProvider(updated, apiKey: input.apiKey)
        if input.select {
            selectProvider(updated)
        }
        return updated
    }

    private func resolvedModel(from info: TomoModelInfo) throws -> TomoResolvedModel {
        guard let providerID = UUID(uuidString: info.providerID),
              let provider = providers.first(where: { $0.id == providerID })
        else {
            throw CompanionError.protocolFailure("The configured model has no provider.")
        }
        let configuration = LocalAPIProviderConfiguration(
            providerName: provider.name,
            upstreamModel: info.name,
            apiKey: getApiKey(for: provider) ?? "",
            chatCompletionsURL: try LocalAPIEndpointBuilder.chatCompletionsURL(
                baseURL: provider.baseURL
            )
        )
        return TomoResolvedModel(
            identifier: info.id,
            provider: provider,
            model: info.name,
            configuration: configuration
        )
    }

    private func requiredNonempty(_ value: String?, label: String) throws -> String {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmed.isEmpty else {
            throw CompanionError.invalidArgument("\(label) is required.")
        }
        return trimmed
    }

    private func normalizedModels(_ models: [String]) -> [String] {
        var seen = Set<String>()
        return models.compactMap { value in
            let model = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !model.isEmpty, seen.insert(model).inserted else { return nil }
            return model
        }
    }

    private func validatedSelectedModel(_ selectedModel: String?, models: [String]) throws -> String? {
        guard let selectedModel else { return models.first }
        guard models.contains(selectedModel) else {
            throw CompanionError.invalidArgument(
                "Selected model '\(selectedModel)' is not in the provider's model list."
            )
        }
        return selectedModel
    }
}

struct TomoResolvedModel: Sendable {
    let identifier: String
    let provider: Provider
    let model: String
    let configuration: LocalAPIProviderConfiguration
}
