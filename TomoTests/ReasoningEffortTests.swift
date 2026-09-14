import Foundation
import SwiftOpenAI
import Testing
@testable import Tomo

struct ReasoningEffortTests {
    @Test func oldProviderDataDecodesWithoutChangingDefaults() throws {
        let data = Data("""
        {"id":"00000000-0000-0000-0000-000000000001","name":"OpenAI","baseURL":"https://api.openai.com/v1","isCustom":false,"models":["gpt-5.2"],"selectedModel":"gpt-5.2"}
        """.utf8)
        let provider = try JSONDecoder().decode(Provider.self, from: data)
        #expect(provider.modelEfforts == nil)
        #expect(provider.effort(for: "gpt-5.2") == nil)
    }

    @Test func effortPersistsPerModelAndProvider() throws {
        var provider = Provider(name: "OpenAI", baseURL: "https://api.openai.com/v1")
        provider.setEffort(.xhigh, for: "gpt-5.2")
        provider.setEffort(.low, for: "gpt-5.1")
        let restored = try JSONDecoder().decode(Provider.self, from: JSONEncoder().encode(provider))
        #expect(restored.effort(for: "gpt-5.2") == .xhigh)
        #expect(restored.effort(for: "gpt-5.1") == .low)
        #expect(restored.effort(for: "gpt-4o") == nil)
        var other = Provider(name: "Another", baseURL: provider.baseURL)
        #expect(other.effort(for: "gpt-5.2") == nil)
        other = restored
        other.setEffort(nil, for: "gpt-5.2")
        #expect(other.modelEfforts?["gpt-5.2"] == nil)
        #expect(other.effort(for: "gpt-5.1") == .low)
    }

    @Test func invalidAndFuturePersistedValuesDoNotBreakProviderLoading() throws {
        var provider = Provider(name: "OpenAI", baseURL: "https://api.openai.com/v1")
        provider.modelEfforts = ["gpt-5.2": "future-level", "gpt-5.1": "xhigh"]
        let restored = try JSONDecoder().decode(Provider.self, from: JSONEncoder().encode(provider))
        #expect(restored.effort(for: "gpt-5.2") == nil)
        #expect(restored.effort(for: "gpt-5.1") == nil)
    }

    @Test func modelVariantsAndProviderBoundariesAreRespected() {
        let openAI = "https://api.openai.com/v1"
        #expect(ModelEffortSupport.levels(baseURL: openAI, model: "gpt-5.2-2025-12-11").contains(.xhigh))
        #expect(!ModelEffortSupport.levels(baseURL: openAI, model: "gpt-5.1").contains(.xhigh))
        #expect(!ModelEffortSupport.levels(baseURL: openAI, model: "gpt-6-astra").contains(.none))
        for model in ["gpt-4o", "o1-preview", "gpt-5.2-chat-latest", "gpt-5.2-pro", "gpt-99", "gpt-5.2-codex"] {
            #expect(ModelEffortSupport.levels(baseURL: openAI, model: model).isEmpty)
        }
        #expect(ModelEffortSupport.levels(baseURL: "https://custom.example/v1", model: "gpt-5.2").isEmpty)
        #expect(ModelEffortSupport.levels(baseURL: "https://api.openai.com.example/v1", model: "gpt-5.2").isEmpty)
        #expect(ModelEffortSupport.levels(baseURL: "https://api.anthropic.com/v1", model: "claude-haiku-4-5").isEmpty)
        #expect(!ModelEffortSupport.levels(baseURL: "https://api.anthropic.com/v1", model: "claude-opus-4-6").contains(.xhigh))
        #expect(ModelEffortSupport.levels(baseURL: "https://api.anthropic.com/v1", model: "claude-opus-4-8").contains(.xhigh))
        #expect(!ModelEffortSupport.levels(baseURL: "https://generativelanguage.googleapis.com/v1beta/openai/", model: "gemini-3.5-flash").contains(.xhigh))
    }

    @Test(arguments: [false, true]) func openAIAndGeminiEncodeEffortForBothRequestModes(stream: Bool) throws {
        for (baseURL, model, effort) in [
            ("https://api.openai.com/v1", "gpt-5.2", ReasoningEffort.xhigh),
            ("https://generativelanguage.googleapis.com/v1beta/openai/", "gemini-3.5-flash", .high),
        ] {
            let request = try inferenceRequest(baseURL: baseURL, model: model, effort: effort, stream: stream)
            let body = try json(request)
            #expect(body["reasoning_effort"] as? String == effort.rawValue)
            #expect(body["stream"] as? Bool == stream)
            #expect(request.url?.path.hasSuffix("/chat/completions") == true)
            #expect(body["thinking"] == nil)
        }
    }

    @Test func defaultOmitsEffortAndCLIOverrideWins() throws {
        let url = "https://api.openai.com/v1"
        let defaultRequest = try inferenceRequest(baseURL: url, model: "gpt-5.2", effort: nil)
        #expect(try json(defaultRequest)["reasoning_effort"] == nil)
        let overridden = try inferenceRequest(baseURL: url, model: "gpt-5.2", effort: .xhigh, options: ["reasoning_effort": "low"])
        #expect(try json(overridden)["reasoning_effort"] as? String == "low")
        for value in ["default", "null"] {
            let reset = try inferenceRequest(baseURL: url, model: "gpt-5.2", effort: .xhigh, options: ["reasoning_effort": value])
            #expect(try json(reset)["reasoning_effort"] == nil)
        }
        #expect(throws: (any Error).self) {
            try inferenceRequest(baseURL: url, model: "gpt-5.1", effort: nil, options: ["reasoning_effort": "xhigh"])
        }
        #expect(throws: (any Error).self) {
            try inferenceRequest(baseURL: "https://api.anthropic.com/v1", model: "claude-haiku-4-5", effort: nil, options: ["reasoning_effort": "high"])
        }
        let custom = try inferenceRequest(baseURL: "https://custom.example/v1", model: "custom-model", effort: nil, options: ["reasoning_effort": "xhigh"])
        #expect(try json(custom)["reasoning_effort"] as? String == "xhigh")
    }

    @Test(arguments: [false, true]) func claudeUsesNativeMessagesAndAdaptiveThinking(stream: Bool) throws {
        let request = try inferenceRequest(baseURL: "https://api.anthropic.com/v1/", model: "claude-opus-4-8", effort: .xhigh, stream: stream)
        let body = try json(request)
        #expect(request.url?.absoluteString == "https://api.anthropic.com/v1/messages")
        #expect(request.value(forHTTPHeaderField: "x-api-key") == "test-key")
        #expect(request.value(forHTTPHeaderField: "anthropic-version") == "2023-06-01")
        #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
        #expect(body["reasoning_effort"] == nil)
        #expect((body["output_config"] as? [String: String])?["effort"] == "xhigh")
        #expect((body["thinking"] as? [String: String])?["type"] == "adaptive")
        #expect(body["max_tokens"] as? Int == 16_000)
        #expect(body["system"] as? String == "Be concise.")
        #expect((body["messages"] as? [[String: Any]])?.count == 1)
        #expect(body["stream"] as? Bool == stream)
    }

    @Test func claudeDefaultAndLegacyEffortDoNotEnableAdaptiveThinking() throws {
        let url = "https://api.anthropic.com/v1"
        let defaultRequest = try inferenceRequest(baseURL: url, model: "claude-opus-4-8", effort: nil)
        #expect(defaultRequest.url?.path == "/v1/chat/completions")
        let legacy = try inferenceRequest(baseURL: url, model: "claude-opus-4-5", effort: .high)
        #expect(try json(legacy)["thinking"] == nil)
    }

    @Test func SDKMessagesPreserveTextImagesAndHistoryInNativeRequest() throws {
        let parameters = ChatCompletionParameters(messages: [
            .init(role: .system, content: .text("System")),
            .init(role: .user, content: .text("First question")),
            .init(role: .assistant, content: .text("First answer")),
            .init(role: .user, content: .contentArray([
                .text("Describe"),
                .imageUrl(.init(url: URL(string: "data:image/png;base64,aGVsbG8=")!)),
            ])),
        ], model: .custom("claude-sonnet-4-6"))
        let sdkBody = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(parameters)) as? [String: Any])
        let request = try AnthropicEffortAdapter.makeRequest(body: sdkBody,
            chatCompletionsURL: URL(string: "https://api.anthropic.com/v1/chat/completions")!, apiKey: "test", effort: .high)
        let body = try json(request)
        #expect(body["system"] as? String == "System")
        let messages = try #require(body["messages"] as? [[String: Any]])
        #expect(messages.count == 3)
        #expect(messages[1]["content"] as? String == "First answer")
        let parts = try #require(messages[2]["content"] as? [[String: Any]])
        let source = try #require(parts[1]["source"] as? [String: String])
        #expect(source == ["type": "base64", "media_type": "image/png", "data": "aGVsbG8="])
    }

    @Test func nativeStreamingSeparatesThinkingFromAnswerAndPropagatesErrors() throws {
        let thinking = try #require(try AnthropicEffortAdapter.chunk(["type": "content_block_delta", "delta": ["type": "thinking_delta", "thinking": "summary"]]))
        let decodedThinking = try JSONDecoder().decode(ChatCompletionChunkObject.self, from: JSONSerialization.data(withJSONObject: thinking))
        #expect(decodedThinking.choices?.first?.delta?.reasoningContent == "summary")
        #expect(decodedThinking.choices?.first?.delta?.content == nil)
        #expect(try AnthropicEffortAdapter.chunk(["type": "content_block_delta", "delta": ["type": "signature_delta", "signature": "opaque"]]) == nil)
        let result = try AnthropicEffortAdapter.chunk(["type": "content_block_delta", "delta": ["type": "text_delta", "text": "Answer"]])
        let chunk = try #require(result)
        let decoded = try JSONDecoder().decode(ChatCompletionChunkObject.self, from: JSONSerialization.data(withJSONObject: chunk))
        #expect(decoded.choices?.first?.delta?.content == "Answer")
        #expect(throws: (any Error).self) {
            try AnthropicEffortAdapter.chunk(["type": "error", "error": ["message": "Overloaded"]])
        }
        #expect(throws: (any Error).self) {
            try AnthropicEffortAdapter.chunk(["type": "message_delta", "delta": ["stop_reason": "max_tokens"]])
        }
    }

    @Test func nativeCompletionSeparatesThinkingAndPreservesUsage() throws {
        let object = try AnthropicEffortAdapter.completion([
            "type": "message", "id": "msg_1", "model": "claude-opus-4-8",
            "content": [["type": "thinking", "thinking": "summary"], ["type": "text", "text": "Answer"]],
            "usage": ["input_tokens": 12, "output_tokens": 34],
        ])
        let decoded = try JSONDecoder().decode(ChatCompletionObject.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(decoded.choices?.first?.message?.content == "Answer")
        #expect(decoded.choices?.first?.message?.reasoningContent == "summary")
        #expect((object["usage"] as? [String: Int])?["completion_tokens"] == 34)
    }

    private func inferenceRequest(baseURL: String, model: String, effort: ReasoningEffort?, stream: Bool = false, options: [String: String] = [:]) throws -> URLRequest {
        var provider = Provider(name: "Test", baseURL: baseURL, models: [model], selectedModel: model)
        provider.setEffort(effort, for: model)
        let resolved = TomoResolvedModel(identifier: "test/\(model)", provider: provider, model: model, configuration: .init(
            providerName: "Test", upstreamModel: model, apiKey: "test-key",
            chatCompletionsURL: try LocalAPIEndpointBuilder.chatCompletionsURL(baseURL: baseURL)
        ))
        return try TomoInferenceService.makeRequest(prompt: .init(text: "Hello", stream: stream, options: options), resolvedModel: resolved, systemPrompt: "Be concise.")
    }

    private func json(_ request: URLRequest) throws -> [String: Any] {
        let data = try #require(request.httpBody)
        let object = try JSONSerialization.jsonObject(with: data)
        return try #require(object as? [String: Any])
    }
}
