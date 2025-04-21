import Foundation
import SwiftOpenAI

class OpenAIService {
    private static var sharedService: OpenAIService?

    private var service: OpenAIService?

    static func shared() -> OpenAIService {
        if sharedService == nil {
            sharedService = OpenAIService()
        }
        return sharedService!
    }

    private var openAIService: (any SwiftOpenAI.OpenAIService)?

    private init() {
        loadOpenAIService()
    }

    private func loadOpenAIService() {
        let apiKey: String
        let baseURL: String

        do {
            apiKey = try KeychainService.retrieve(key: APIConfig.apiKeyIdentifier)

            // Get base URL from UserDefaults, if not found use default
            if let storedBaseURL = UserDefaults.standard.string(forKey: APIConfig.baseURLKey) {
                baseURL = storedBaseURL
            } else {
                baseURL = APIConfig.defaultBaseURL
            }

            // Initialize the service with the retrieved settings
            if !baseURL.isEmpty && baseURL != APIConfig.defaultBaseURL {
                openAIService = OpenAIServiceFactory.service(
                    apiKey: apiKey,
                    overrideBaseURL: baseURL,
                    debugEnabled: true
                )
            } else {
                openAIService = OpenAIServiceFactory.service(
                    apiKey: apiKey,
                    debugEnabled: true
                )
            }
        } catch {
            openAIService = nil
        }
    }

    /// Reload the service with the latest settings from both keychain (API key) and UserDefaults (base URL)
    func reload() {
        loadOpenAIService()
    }

    /// Get the underlying OpenAI service if available
    func getService() -> (any SwiftOpenAI.OpenAIService)? {
        return openAIService
    }

    /// Check if the OpenAI service is properly configured
    var isConfigured: Bool {
        return openAIService != nil
    }

    /// Convenience method to start a chat with the OpenAI service
    func chat(
        messages: [ChatCompletionParameters.Message],
        model: Model = .gpt4o
    ) async throws -> ChatCompletionObject {
        guard let service = openAIService else {
            throw NSError(
                domain: "OpenAIService",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "OpenAI service is not configured"]
            )
        }

        let parameters = ChatCompletionParameters(
            messages: messages,
            model: model
        )

        return try await service.startChat(parameters: parameters)
    }

    /// Convenience method to start a streamed chat with the OpenAI service
    func streamChat(
        messages: [ChatCompletionParameters.Message],
        model: Model = .gpt4o
    ) async throws -> AsyncThrowingStream<ChatCompletionChunkObject, Error> {
        guard let service = openAIService else {
            throw NSError(
                domain: "OpenAIService",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "OpenAI service is not configured"]
            )
        }

        let parameters = ChatCompletionParameters(
            messages: messages,
            model: model
        )

        return try await service.startStreamedChat(parameters: parameters)
    }
}
