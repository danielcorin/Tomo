import Foundation
import SwiftOpenAI

#if DEBUG
private let isDebugLoggingEnabled = ProcessInfo.processInfo.environment["TOMO_DEBUG_API_LOGGING"] == "1"
#else
private let isDebugLoggingEnabled = false
#endif

enum OpenAIServiceError: LocalizedError {
    case notConfigured
    case apiError(message: String)
    case transport(underlying: Error)

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return "The selected provider is not configured"
        case let .apiError(message):
            return message
        case let .transport(underlying):
            return "Failed to communicate with OpenAI Compatible API: \(underlying.localizedDescription)"
        }
    }
}

@MainActor
class OpenAIService {
    struct Configuration {
        let apiKey: String?
        let baseURL: String?
        let model: String?
        var effort: ReasoningEffort? = nil
        var providerName: String? = nil
    }

    private static var sharedService: OpenAIService?

    static func shared() -> OpenAIService {
        if sharedService == nil {
            sharedService = OpenAIService()
        }
        return sharedService!
    }

    static func createTemporary(apiKey: String, baseURL: String, model: String, effort: ReasoningEffort? = nil) -> OpenAIService {
        return OpenAIService(configurationLoader: {
            Configuration(apiKey: apiKey, baseURL: baseURL, model: model, effort: effort)
        })
    }

    private let configurationLoader: () -> Configuration
    private let anthropicCatalog: AnthropicModelCatalog
    private var openAIService: (any SwiftOpenAI.OpenAIService)?
    private var currentModel: String = AppConfig.defaultModel
    private var currentBaseURL: String = AppConfig.defaultBaseURL
    private var currentAPIKey: String = ""
    private var currentEffort: ReasoningEffort?
    private(set) var configurationErrorMessage: String?

    private static func sessionConfiguration() -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 600
        configuration.timeoutIntervalForResource = 3_600
        return configuration
    }

    private convenience init() {
        self.init(configurationLoader: {
            let manager = ProviderConfigurationManager.shared
            let configuration = manager.getCurrentConfiguration()
            let provider = manager.selectedProvider
            return Configuration(
                apiKey: configuration.apiKey,
                baseURL: configuration.baseURL,
                model: configuration.model,
                effort: configuration.model.flatMap { provider?.effort(for: $0) },
                providerName: provider?.name
            )
        })
    }

    init(configurationLoader: @escaping () -> Configuration, anthropicCatalog: AnthropicModelCatalog = .shared) {
        self.configurationLoader = configurationLoader
        self.anthropicCatalog = anthropicCatalog
        loadOpenAIService()
    }

    private func loadOpenAIService() {
        let configuration = configurationLoader()
        // Model identity must reflect the selection even when Keychain is unavailable.
        currentModel = configuration.model ?? AppConfig.defaultModel
        currentBaseURL = configuration.baseURL ?? AppConfig.defaultBaseURL
        currentAPIKey = configuration.apiKey ?? ""
        currentEffort = configuration.effort
        openAIService = nil
        configurationErrorMessage = nil

        guard let baseURL = configuration.baseURL else {
            configurationErrorMessage = "No provider is selected. Choose a model or configure a provider in Settings."
            return
        }

        guard !currentAPIKey.isEmpty else {
            let providerName = configuration.providerName ?? "the selected provider"
            configurationErrorMessage = "The API key for \(providerName) is missing or could not be read. Check the provider in Settings."
            return
        }
        let apiKey = currentAPIKey

        if baseURL != AppConfig.defaultBaseURL {
            let (parsedBaseURL, proxyPath, version) = OpenAIURLParser.parseServiceURL(baseURL)

            openAIService = OpenAIServiceFactory.service(
                apiKey: apiKey,
                overrideBaseURL: parsedBaseURL,
                configuration: Self.sessionConfiguration(),
                proxyPath: proxyPath,
                overrideVersion: version,
                debugEnabled: isDebugLoggingEnabled
            )
        } else {
            openAIService = OpenAIServiceFactory.service(
                apiKey: apiKey,
                configuration: Self.sessionConfiguration(),
                debugEnabled: isDebugLoggingEnabled
            )
        }
    }

    func reload() {
        loadOpenAIService()
        NotificationCenter.default.post(name: .openAIServiceReloaded, object: nil)
    }

    func getService() -> (any SwiftOpenAI.OpenAIService)? {
        return openAIService
    }

    var isConfigured: Bool {
        return openAIService != nil
    }

    var model: String {
        return currentModel
    }

    func chat(
        messages: [ChatCompletionParameters.Message],
        model: Model = .custom("")
    ) async throws -> ChatCompletionObject {
        guard openAIService != nil else {
            throw OpenAIServiceError.notConfigured
        }

        let modelToUse: Model
        if case let .custom(value) = model, value.isEmpty {
            modelToUse = .custom(currentModel)
        } else {
            modelToUse = model
        }

        var parameters = ChatCompletionParameters(
            messages: messages,
            model: modelToUse
        )

        let configuration = requestConfiguration
        let baseURL = configuration.baseURL
        let apiKey = configuration.apiKey
        await ModelEffortSupport.refreshIfNeeded(baseURL: baseURL, apiKey: apiKey, model: parameters.model, anthropicCatalog: anthropicCatalog)
        try Task.checkCancellation()
        try configureEffort(&parameters, configuration: configuration)
        if OpenRouterReasoningAdapter.isOpenRouter(baseURL: baseURL) {
            var body = try JSONSerialization.jsonObject(with: JSONEncoder().encode(parameters)) as? [String: Any] ?? [:]
            body["stream"] = false
            let request = try OpenRouterReasoningAdapter.makeRequest(body: body, baseURL: baseURL, apiKey: apiKey, includeThinking: false)
            return try await ThinkingSummaryStreamService.shared.chatCompletions(request)
        }
        if let request = try anthropicRequest(parameters: parameters, stream: false, configuration: configuration) {
            return try await AnthropicEffortService.shared.chat(request)
        }

        let request = try ChatCompletionsAdapter.makeRequest(
            parameters: parameters, baseURL: baseURL, apiKey: apiKey, stream: false
        )
        return try await ThinkingSummaryStreamService.shared.chatCompletions(request)
    }

    func streamChat(
        messages: [ChatCompletionParameters.Message],
        model: Model = .custom("")
    ) async throws -> AsyncThrowingStream<ChatCompletionChunkObject, Error> {
        guard openAIService != nil else {
            throw OpenAIServiceError.notConfigured
        }

        let modelToUse: Model
        if case let .custom(value) = model, value.isEmpty {
            modelToUse = .custom(currentModel)
        } else {
            modelToUse = model
        }

        var parameters = ChatCompletionParameters(
            messages: messages,
            model: modelToUse
        )

        let configuration = requestConfiguration
        let baseURL = configuration.baseURL
        let apiKey = configuration.apiKey
        await ModelEffortSupport.refreshIfNeeded(baseURL: baseURL, apiKey: apiKey, model: parameters.model, anthropicCatalog: anthropicCatalog)
        try Task.checkCancellation()
        try configureEffort(&parameters, configuration: configuration)
        if let summaryRequest = try ThinkingSummaryRequest.make(parameters: parameters, baseURL: baseURL, apiKey: apiKey) {
            return ThinkingSummaryStreamService.shared.stream(summaryRequest)
        }
        if let request = try anthropicRequest(parameters: parameters, stream: true, configuration: configuration) {
            return AnthropicEffortService.shared.stream(request)
        }

        let request = try ChatCompletionsAdapter.makeRequest(
            parameters: parameters, baseURL: baseURL, apiKey: apiKey, stream: true
        )
        return ThinkingSummaryStreamService.shared.stream(.init(format: .chatCompletions, request: request))
    }

    private struct RequestConfiguration {
        let apiKey: String
        let baseURL: String
        let model: String
        let effort: ReasoningEffort?
    }

    private var requestConfiguration: RequestConfiguration {
        RequestConfiguration(apiKey: currentAPIKey, baseURL: currentBaseURL, model: currentModel, effort: currentEffort)
    }

    private func configureEffort(_ parameters: inout ChatCompletionParameters, configuration: RequestConfiguration) throws {
        // An explicit model override must not inherit another model's effort selection.
        guard parameters.model == configuration.model, let effort = configuration.effort else { return }
        if !OpenRouterReasoningAdapter.isOpenRouter(baseURL: configuration.baseURL) {
            try ModelEffortSupport.validate(effort, baseURL: configuration.baseURL, model: parameters.model, anthropicCatalog: anthropicCatalog)
        }
        parameters.reasoningEffort = effort.rawValue
    }

    private func anthropicRequest(parameters: ChatCompletionParameters, stream: Bool, configuration: RequestConfiguration) throws -> URLRequest? {
        guard ModelEffortSupport.isAnthropic(baseURL: configuration.baseURL) else { return nil }
        let effort = parameters.reasoningEffort.flatMap(ReasoningEffort.init(rawValue:))
        // Claude 5 thinks by default. Preserve the older models' opt-in thinking behavior.
        let defaultThinking = ModelEffortSupport.anthropicThinksByDefault(baseURL: configuration.baseURL, model: parameters.model)
        guard effort != nil || (stream && defaultThinking) else { return nil }
        var body = try JSONSerialization.jsonObject(with: JSONEncoder().encode(parameters)) as? [String: Any] ?? [:]
        body["stream"] = stream
        return try AnthropicEffortAdapter.makeRequest(
            body: body,
            chatCompletionsURL: LocalAPIEndpointBuilder.chatCompletionsURL(baseURL: configuration.baseURL),
            apiKey: configuration.apiKey,
            effort: effort,
            includeThinking: stream, catalog: anthropicCatalog
        )
    }
}
