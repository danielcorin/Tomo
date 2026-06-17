import Foundation
import SwiftOpenAI

#if DEBUG
private let isDebugLoggingEnabled = true
#else
private let isDebugLoggingEnabled = false
#endif

class OpenAIService {
    private static var sharedService: OpenAIService?

    private var service: OpenAIService?

    @MainActor
    static func shared() -> OpenAIService {
        if sharedService == nil {
            sharedService = OpenAIService()
        }
        return sharedService!
    }

    static func createTemporary(apiKey: String, baseURL: String, model: String) -> OpenAIService {
        return OpenAIService(apiKey: apiKey, baseURL: baseURL, model: model)
    }

    private var openAIService: (any SwiftOpenAI.OpenAIService)?
    private var currentModel: String = AppConfig.defaultModel

    @MainActor
    private init() {
        loadOpenAIService()
    }

    private init(apiKey: String, baseURL: String, model: String) {
        currentModel = model
        loadOpenAIService(apiKey: apiKey, baseURL: baseURL, model: model)
    }

    @MainActor
    private func loadOpenAIService() {
        let configuration = ProviderConfigurationManager.shared.getCurrentConfiguration()

        guard let apiKey = configuration.apiKey,
              let baseURL = configuration.baseURL,
              !apiKey.isEmpty
        else {
            openAIService = nil
            return
        }

        if let model = configuration.model {
            currentModel = model
        } else {
            currentModel = AppConfig.defaultModel
        }

        if baseURL != AppConfig.defaultBaseURL {
            let (parsedBaseURL, proxyPath, version) = OpenAIURLParser.parseServiceURL(baseURL)

            openAIService = OpenAIServiceFactory.service(
                apiKey: apiKey,
                overrideBaseURL: parsedBaseURL,
                proxyPath: proxyPath,
                overrideVersion: version,
                debugEnabled: isDebugLoggingEnabled
            )
        } else {
            openAIService = OpenAIServiceFactory.service(
                apiKey: apiKey,
                debugEnabled: isDebugLoggingEnabled
            )
        }
    }

    private func loadOpenAIService(apiKey: String, baseURL: String, model: String) {
        guard !apiKey.isEmpty else {
            openAIService = nil
            return
        }

        currentModel = model

        if baseURL != AppConfig.defaultBaseURL {
            let (parsedBaseURL, proxyPath, version) = OpenAIURLParser.parseServiceURL(baseURL)

            openAIService = OpenAIServiceFactory.service(
                apiKey: apiKey,
                overrideBaseURL: parsedBaseURL,
                proxyPath: proxyPath,
                overrideVersion: version,
                debugEnabled: isDebugLoggingEnabled
            )
        } else {
            openAIService = OpenAIServiceFactory.service(
                apiKey: apiKey,
                debugEnabled: isDebugLoggingEnabled
            )
        }
    }

    @MainActor
    func reload() {
        loadOpenAIService()
        // Post notification that the service has been reloaded
        NotificationCenter.default.post(name: .openAIServiceReloaded, object: nil)
    }

    /// Get the underlying OpenAI service if available
    func getService() -> (any SwiftOpenAI.OpenAIService)? {
        return openAIService
    }

    /// Check if the OpenAI service is properly configured
    var isConfigured: Bool {
        return openAIService != nil
    }

    /// Get the current model name
    var model: String {
        return currentModel
    }

    /// Convenience method to start a chat with the OpenAI service
    func chat(
        messages: [ChatCompletionParameters.Message],
        model: Model = .custom("")
    ) async throws -> ChatCompletionObject {
        guard let service = openAIService else {
            throw NSError(
                domain: "OpenAIService",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "OpenAI service is not configured"]
            )
        }

        // Determine which model to use
        let modelToUse: Model
        if case let .custom(value) = model, value.isEmpty {
            modelToUse = .custom(currentModel)
        } else {
            modelToUse = model
        }

        let parameters = ChatCompletionParameters(
            messages: messages,
            model: modelToUse
        )

        do {
            let result = try await service.startChat(parameters: parameters)
            return result
        } catch let error as APIError {
            // Convert APIError to NSError with more detailed information in the userInfo
            throw NSError(
                domain: "OpenAIService",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: error.displayDescription]
            )
        } catch {
            // For other errors, just wrap them with a better description
            throw NSError(
                domain: "OpenAIService",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Failed to communicate with OpenAI CompatibleAPI: \(error.localizedDescription)"]
            )
        }
    }

    /// Convenience method to start a streamed chat with the OpenAI service
    func streamChat(
        messages: [ChatCompletionParameters.Message],
        model: Model = .custom("")
    ) async throws -> AsyncThrowingStream<ChatCompletionChunkObject, Error> {
        guard let service = openAIService else {
            throw NSError(
                domain: "OpenAIService",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "OpenAI service is not configured"]
            )
        }

        // Determine which model to use
        let modelToUse: Model
        if case let .custom(value) = model, value.isEmpty {
            modelToUse = .custom(currentModel)
        } else {
            modelToUse = model
        }

        let parameters = ChatCompletionParameters(
            messages: messages,
            model: modelToUse
        )

        do {
            let stream = try await service.startStreamedChat(parameters: parameters)
            return stream
        } catch let error as APIError {
            // Convert APIError to NSError with more detailed information in the userInfo
            throw NSError(
                domain: "OpenAIService",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: error.displayDescription]
            )
        } catch {
            // For other errors, just wrap them with a better description
            throw NSError(
                domain: "OpenAIService",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Failed to stream from OpenAI Compatible API: \(error.localizedDescription)"]
            )
        }
    }
}
