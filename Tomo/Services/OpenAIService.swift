import Foundation
import SwiftOpenAI

#if DEBUG
private let isDebugLoggingEnabled = true
#else
private let isDebugLoggingEnabled = false
#endif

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
            throw NSError(
                domain: "OpenAIService",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "OpenAI service is not configured"]
            )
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
            throw NSError(
                domain: "OpenAIService",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: error.displayDescription]
            )
        } catch {
            throw NSError(
                domain: "OpenAIService",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Failed to communicate with OpenAI CompatibleAPI: \(error.localizedDescription)"]
            )
        }
    }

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
            throw NSError(
                domain: "OpenAIService",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: error.displayDescription]
            )
        } catch {
            throw NSError(
                domain: "OpenAIService",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Failed to stream from OpenAI Compatible API: \(error.localizedDescription)"]
            )
        }
    }
}
