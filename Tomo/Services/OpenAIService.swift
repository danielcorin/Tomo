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
            return "OpenAI service is not configured"
        case let .apiError(message):
            return message
        case let .transport(underlying):
            return "Failed to communicate with OpenAI Compatible API: \(underlying.localizedDescription)"
        }
    }
}

@MainActor
class OpenAIService {
    private static var sharedService: OpenAIService?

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

    private init() {
        loadOpenAIService()
    }

    private init(apiKey: String, baseURL: String, model: String) {
        currentModel = model
        loadOpenAIService(apiKey: apiKey, baseURL: baseURL, model: model)
    }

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
        guard let service = openAIService else {
            throw OpenAIServiceError.notConfigured
        }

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
            throw OpenAIServiceError.apiError(message: error.displayDescription)
        } catch {
            throw OpenAIServiceError.transport(underlying: error)
        }
    }

    func streamChat(
        messages: [ChatCompletionParameters.Message],
        model: Model = .custom("")
    ) async throws -> AsyncThrowingStream<ChatCompletionChunkObject, Error> {
        guard let service = openAIService else {
            throw OpenAIServiceError.notConfigured
        }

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
            throw OpenAIServiceError.apiError(message: error.displayDescription)
        } catch {
            throw OpenAIServiceError.transport(underlying: error)
        }
    }
}
