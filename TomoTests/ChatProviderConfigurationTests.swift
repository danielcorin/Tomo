import Foundation
import Testing
@testable import Tomo

@MainActor
struct ChatProviderConfigurationTests {
    @Test func unavailableAnthropicKeyKeepsTheSelectedModelAndNamesTheProvider() async {
        let service = OpenAIService(configurationLoader: {
            .init(
                apiKey: nil,
                baseURL: "https://api.anthropic.com/v1",
                model: "claude-opus-4-8",
                effort: .max,
                providerName: "Anthropic"
            )
        })
        #expect(service.model == "claude-opus-4-8")
        #expect(!service.isConfigured)
        let viewModel = ChatViewModel(openAIService: service)
        viewModel.commitExternalUserMessage(text: "Question", images: [])

        await viewModel.streaming.startStreamingResponse()

        #expect(viewModel.messages.last?.modelName == "claude-opus-4-8")
        #expect(viewModel.messages.last?.content.contains("Anthropic") == true)
        #expect(viewModel.messages.last?.content.contains("OpenAI") == false)
        #expect(viewModel.messages.last?.error != nil)
        #expect(!viewModel.isProcessing)
    }

    @Test func switchingToAProviderWithoutAKeyClearsThePreviousClient() async {
        var configuration = OpenAIService.Configuration(
            apiKey: "fixture",
            baseURL: "https://api.openai.com/v1",
            model: "gpt-4o-mini"
        )
        let service = OpenAIService(configurationLoader: { configuration })
        #expect(service.isConfigured)
        configuration = .init(
            apiKey: "",
            baseURL: "https://api.anthropic.com/v1",
            model: "claude-opus-4-8",
            providerName: "Anthropic"
        )
        let viewModel = ChatViewModel(openAIService: service)
        viewModel.commitExternalUserMessage(text: "Question", images: [])

        await viewModel.streaming.startStreamingResponse()

        #expect(!service.isConfigured)
        #expect(service.getService() == nil)
        #expect(service.model == "claude-opus-4-8")
        #expect(viewModel.messages.last?.modelName == "claude-opus-4-8")
    }

    @Test func sendingRetriesCredentialsAndStreamsWithTheCurrentModel() async throws {
        let server = try LocalHTTPServer(port: 0) { request in
            let body = (try? JSONSerialization.jsonObject(with: request.body)) as? [String: Any]
            let requestedModel = body?["model"] as? String ?? "missing model"
            let chunk = (try? JSONSerialization.data(withJSONObject: [
                "choices": [["index": 0, "delta": ["content": requestedModel]]],
            ])) ?? Data()
            return LocalHTTPResponse(
                statusCode: 200,
                headers: ["Content-Type": "text/event-stream"],
                body: .stream(AsyncThrowingStream { continuation in
                    continuation.yield(Data("data: ".utf8) + chunk + Data("\n\ndata: [DONE]\n\n".utf8))
                    continuation.finish()
                })
            )
        }
        defer { server.stop() }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            server.start { continuation.resume(with: $0) }
        }
        let port = try #require(server.boundPort)
        var configuration = OpenAIService.Configuration(
            apiKey: nil,
            baseURL: "http://127.0.0.1:\(port)/v1",
            model: "initial-model"
        )
        let service = OpenAIService(configurationLoader: { configuration })
        let viewModel = ChatViewModel(openAIService: service)
        #expect(!service.isConfigured)
        configuration = .init(
            apiKey: "fixture",
            baseURL: "http://127.0.0.1:\(port)/v1",
            model: "selected-model"
        )
        viewModel.commitExternalUserMessage(text: "Question", images: [])

        await viewModel.streaming.startStreamingResponse()
        await viewModel.streaming.streamingTask?.value

        #expect(service.isConfigured)
        #expect(service.configurationErrorMessage == nil)
        #expect(viewModel.messages.last?.modelName == "selected-model")
        #expect(viewModel.messages.last?.content == "selected-model")
        #expect(viewModel.messages.last?.error == nil)
        #expect(!viewModel.isProcessing)
    }

    @Test func requestOverridesDoNotReloadTheSelectedService() async {
        var selectedConfigurationLoads = 0
        let service = OpenAIService(configurationLoader: {
            selectedConfigurationLoads += 1
            return .init(apiKey: nil, baseURL: nil, model: nil)
        })
        let override = OpenAIService.createTemporary(
            apiKey: "",
            baseURL: "https://api.anthropic.com/v1",
            model: "override-model"
        )
        let viewModel = ChatViewModel(openAIService: service)
        viewModel.commitExternalUserMessage(text: "Question", images: [])

        await viewModel.streaming.startStreamingResponse(overrides: ChatRequestOverrides(
            service: override, modelName: "override-model", systemPrompt: "", personaID: nil
        ))

        #expect(selectedConfigurationLoads == 1)
        #expect(viewModel.messages.last?.modelName == "override-model")
        #expect(viewModel.messages.last?.error != nil)
    }
}
