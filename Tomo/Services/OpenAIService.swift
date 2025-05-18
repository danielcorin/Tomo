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
    private var currentModel: String = AppConfig.defaultModel

    private init() {
        loadOpenAIService()
    }

    private func loadOpenAIService() {
        let apiKey: String
        let baseURL: String

        do {
            apiKey = try KeychainService.retrieve(key: AppConfig.apiKeyIdentifier)

            // Get base URL from UserDefaults, if not found use default
            if let storedBaseURL = UserDefaults.standard.string(forKey: AppConfig.baseURLKey) {
                baseURL = storedBaseURL
            } else {
                baseURL = AppConfig.defaultBaseURL
            }

            // Get model from UserDefaults, if not found use default
            if let storedModel = UserDefaults.standard.string(forKey: AppConfig.modelKey) {
                currentModel = storedModel
            } else {
                currentModel = AppConfig.defaultModel
            }

            // Initialize the service with the retrieved settings
            if !baseURL.isEmpty && baseURL != AppConfig.defaultBaseURL {
                // Parse the URL to determine the correct parameters
                let (parsedBaseURL, proxyPath, version) = OpenAIURLParser.parseServiceURL(baseURL)

                // Create the service with the appropriate parameters based on URL structure
                openAIService = OpenAIServiceFactory.service(
                    apiKey: apiKey,
                    overrideBaseURL: parsedBaseURL,
                    proxyPath: proxyPath,
                    overrideVersion: version,
                    debugEnabled: true
                )
            } else {
                // Use default OpenAI service with just the API key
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
        if case .custom(let value) = model, value.isEmpty {
            modelToUse = .custom(currentModel)
        } else {
            modelToUse = model
        }

        let parameters = ChatCompletionParameters(
            messages: messages,
            model: modelToUse
        )

        do {
            return try await service.startChat(parameters: parameters)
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
        if case .custom(let value) = model, value.isEmpty {
            modelToUse = .custom(currentModel)
        } else {
            modelToUse = model
        }

        let parameters = ChatCompletionParameters(
            messages: messages,
            model: modelToUse
        )

        do {
            return try await service.startStreamedChat(parameters: parameters)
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
