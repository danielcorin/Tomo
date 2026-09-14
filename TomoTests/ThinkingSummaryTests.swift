import Foundation
import SwiftOpenAI
import Testing
@testable import Tomo

struct ThinkingSummaryTests {
    private let openAI = "https://api.openai.com/v1"
    private let google = "https://generativelanguage.googleapis.com/v1beta/openai/"

    @Test func openAIRequestsSummariesAndPreservesEffortAndConversation() throws {
        let summary = try #require(try ThinkingSummaryRequest.make(parameters: parameters("gpt-6-astra", effort: "xhigh"), baseURL: openAI, apiKey: "fixture"))
        #expect(summary.request.url?.path == "/v1/responses")
        #expect(summary.request.value(forHTTPHeaderField: "Authorization") == "Bearer fixture")
        let body = try json(summary.request)
        #expect(body["store"] as? Bool == false)
        #expect(body["stream"] as? Bool == true)
        #expect(body["reasoning"] as? [String: String] == ["effort": "xhigh", "summary": "auto"])
        let input = try #require(body["input"] as? [[String: Any]])
        #expect(input.count == 4)
        #expect(input[0]["content"] as? String == "System")
        #expect(input[2]["role"] as? String == "assistant")
        #expect(input[2]["content"] as? String == "Previous answer")
        let parts = try #require(input[3]["content"] as? [[String: Any]])
        #expect(parts[0]["type"] as? String == "input_text")
        #expect(parts[1]["image_url"] as? String == "data:image/png;base64,aGVsbG8=")
    }

    @Test func defaultsRemainUnspecifiedAndUnsupportedModelsKeepChatCompletions() throws {
        for (url, model) in [(openAI, "gpt-6-astra"), (google, "gemini-3.8-flash")] {
            let summary = try #require(try ThinkingSummaryRequest.make(parameters: parameters(model), baseURL: url, apiKey: "fixture"))
            let body = try json(summary.request)
            #expect((body["reasoning"] as? [String: String])?["effort"] == nil)
            let thinking = (body["generationConfig"] as? [String: Any])?["thinkingConfig"] as? [String: Any]
            #expect(thinking?["thinkingLevel"] == nil)
            #expect(thinking?["thinkingBudget"] == nil)
        }
        for (url, model, effort) in [
            (openAI, "gpt-4o", "high"), (openAI, "o1", "high"), (openAI, "o3-mini", "high"),
            (openAI, "gpt-5.2", "none"), (google, "gemini-2.5-flash", "none"),
            ("https://compatible.example/v1", "gpt-6-astra", "xhigh"),
        ] {
            #expect(try ThinkingSummaryRequest.make(parameters: parameters(model, effort: effort), baseURL: url, apiKey: "fixture") == nil)
        }
        for model in ["o3", "o3-2025-04-16", "o4-mini", "o4-mini-2025-04-16"] {
            #expect(try ThinkingSummaryRequest.make(parameters: parameters(model), baseURL: openAI, apiKey: "fixture") != nil)
        }
    }

    @Test(arguments: ["gemini-3.8-flash", "gemini-2.5-pro"])
    func googlePreservesEffortSystemHistoryAndImages(model: String) throws {
        let summary = try #require(try ThinkingSummaryRequest.make(parameters: parameters(model, effort: "high"), baseURL: google, apiKey: "fixture"))
        #expect(summary.request.url?.path == "/v1beta/models/\(model):streamGenerateContent")
        #expect(summary.request.value(forHTTPHeaderField: "x-goog-api-key") == "fixture")
        let body = try json(summary.request)
        let thinking = try #require((body["generationConfig"] as? [String: Any])?["thinkingConfig"] as? [String: Any])
        #expect(thinking["includeThoughts"] as? Bool == true)
        if model.contains("2.5") { #expect(thinking["thinkingBudget"] as? Int == 24_576) }
        else { #expect(thinking["thinkingLevel"] as? String == "high") }
        let system = body["systemInstruction"] as? [String: Any]
        #expect((system?["parts"] as? [[String: String]])?.first?["text"] == "System")
        let contents = try #require(body["contents"] as? [[String: Any]])
        #expect(contents.count == 3)
        #expect(contents[1]["role"] as? String == "model")
        let parts = try #require(contents[2]["parts"] as? [[String: Any]])
        #expect(parts[1]["inlineData"] as? [String: String] == ["mimeType": "image/png", "data": "aGVsbG8="])
    }

    @Test func claudeRequestsVisibleSummariesOnlyForUIStreaming() throws {
        for includeThinking in [true, false] {
            let body = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(parameters("claude-opus-4-8"))) as? [String: Any])
            let request = try AnthropicEffortAdapter.makeRequest(body: body,
                chatCompletionsURL: URL(string: "https://api.anthropic.com/v1/chat/completions")!, apiKey: "fixture",
                effort: .xhigh, includeThinking: includeThinking)
            #expect((try json(request)["thinking"] as? [String: String])?["display"] == (includeThinking ? "summarized" : "omitted"))
        }
    }

    @Test func openAISummaryPartsAreSeparatedAndNeverMixedWithAnswer() throws {
        var parser = ThinkingSummaryParser(format: .openAIResponses)
        var chunks: [ChatCompletionChunkObject] = []
        let events: [[String: Any]] = [
            ["type": "response.reasoning_summary_part.added"],
            ["type": "response.reasoning_summary_text.delta", "delta": "First"],
            ["type": "response.reasoning_summary_text.delta", "delta": " section"],
            ["type": "response.reasoning_summary_part.added"],
            ["type": "response.reasoning_summary_text.delta", "delta": "Second section"],
            ["type": "response.output_text.delta", "delta": "Answer"],
            ["type": "response.completed"],
        ]
        for object in events { chunks += try parser.chunks(object) }
        #expect(chunks.compactMap { $0.choices?.first?.delta?.reasoningContent }.joined() == "First section\n\nSecond section")
        #expect(chunks.compactMap { $0.choices?.first?.delta?.content }.joined() == "Answer")
        #expect(parser.finished)
    }

    @Test func googleIgnoresOpaqueSignaturesAndSeparatesThoughtParts() throws {
        var parser = ThinkingSummaryParser(format: .geminiGenerateContent)
        let chunks = try parser.chunks(["candidates": [["content": ["parts": [
            ["thoughtSignature": "opaque"], ["thought": true, "text": "Summary"], ["text": "Answer"],
        ]], "finishReason": "STOP"]]])
        #expect(chunks.count == 2)
        #expect(chunks.first?.choices?.first?.delta?.reasoningContent == "Summary")
        #expect(chunks.last?.choices?.first?.delta?.content == "Answer")
        #expect(parser.finished)
    }

    @Test func onlySummarySpecificRejectionsAllowFallback() throws {
        let summary = try #require(try ThinkingSummaryRequest.make(parameters: parameters("gpt-6-astra", effort: "high"), baseURL: openAI, apiKey: "fixture"))
        let fallback = try #require(try summary.withoutUnavailableSummary(status: 403, error: ["message": "Your organization must be verified to generate reasoning summaries."]))
        #expect(try json(fallback)["reasoning"] as? [String: String] == ["effort": "high"])
        #expect(try summary.withoutUnavailableSummary(status: 401, error: ["message": "Invalid API key"]) == nil)
        #expect(try summary.withoutUnavailableSummary(status: 429, error: ["param": "reasoning.summary"]) == nil)
        #expect(try summary.withoutUnavailableSummary(status: 400, error: ["param": "reasoning.effort"]) == nil)
    }

    @Test(arguments: ["openai", "google", "fallback", "no-summary"])
    func streamsThroughTransportWithArbitraryByteBoundaries(scenario: String) async throws {
        var answer = ""
        var thinking = ""
        for try await chunk in service().stream(fixture(scenario)) {
            answer += chunk.choices?.first?.delta?.content ?? ""
            thinking += chunk.choices?.first?.delta?.reasoningContent ?? ""
        }
        #expect(answer == "Hello 🌍")
        #expect(thinking == (["fallback", "no-summary"].contains(scenario) ? "" : "Summary 🌍"))
    }

    @Test(arguments: ["truncated", "http-error", "failed", "incomplete", "google-blocked", "google-limit"])
    func incompleteAndFailedStreamsThrow(scenario: String) async {
        do {
            for try await _ in service().stream(fixture(scenario)) {}
            Issue.record("Expected a provider error for \(scenario)")
        } catch { #expect(!error.localizedDescription.isEmpty) }
    }

    private func parameters(_ model: String, effort: String? = nil) -> ChatCompletionParameters {
        var result = ChatCompletionParameters(messages: [
            .init(role: .system, content: .text("System")),
            .init(role: .user, content: .text("First")),
            .init(role: .assistant, content: .text("Previous answer")),
            .init(role: .user, content: .contentArray([
                .text("Describe"), .imageUrl(.init(url: URL(string: "data:image/png;base64,aGVsbG8=")!)),
            ])),
        ], model: .custom(model))
        result.reasoningEffort = effort
        return result
    }

    private func json(_ request: URLRequest) throws -> [String: Any] {
        let data = try #require(request.httpBody)
        return try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private func fixture(_ scenario: String) -> ThinkingSummaryRequest {
        var request = URLRequest(url: URL(string: "https://thinking-tests.invalid/\(scenario)")!)
        request.httpBody = Data(#"{"reasoning":{"summary":"auto","effort":"high"}}"#.utf8)
        return ThinkingSummaryRequest(format: scenario.hasPrefix("google") ? .geminiGenerateContent : .openAIResponses, request: request)
    }

    private func service() -> ThinkingSummaryStreamService {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ThinkingFixtureProtocol.self]
        return ThinkingSummaryStreamService(session: URLSession(configuration: configuration))
    }
}

private final class ThinkingFixtureProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let scenario = request.url!.lastPathComponent
        let body: String
        var status = 200
        let hasSummary = String(data: request.httpBody ?? Data(), encoding: .utf8)?.contains("summary") == true
        switch scenario {
        case "http-error":
            status = 429
            body = #"{"error":{"message":"Rate limited"}}"#
        case "fallback" where hasSummary:
            status = 403
            body = #"{"error":{"message":"Reasoning summaries require verification","param":"reasoning.summary"}}"#
        case "failed": body = "data: {\"type\":\"response.failed\",\"response\":{\"error\":{\"message\":\"Failed\"}}}\n\n"
        case "incomplete": body = "data: {\"type\":\"response.incomplete\",\"response\":{\"incomplete_details\":{\"reason\":\"max_output_tokens\"}}}\n\n"
        case "google-blocked": body = "data: {\"promptFeedback\":{\"blockReason\":\"SAFETY\"}}\n\n"
        case "google-limit": body = "data: {\"candidates\":[{\"finishReason\":\"MAX_TOKENS\"}]}\n\n"
        case "google":
            body = "data: {\"candidates\":[{\"content\":{\"parts\":[{\"thought\":true,\"text\":\"Summary 🌍\"},{\"text\":\"Hello 🌍\"}]},\"finishReason\":\"STOP\"}]}\n\n"
        default:
            let summary = ["fallback", "no-summary"].contains(scenario) ? "" : "data: {\"type\":\"response.reasoning_summary_text.delta\",\"delta\":\"Summary 🌍\"}\n\n"
            body = summary + "data: {\"type\":\"response.output_text.delta\",\"delta\":\"Hello 🌍\"}\n\n"
                + (scenario == "truncated" ? "" : "data: {\"type\":\"response.completed\"}\n\n")
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "text/event-stream"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        for byte in body.utf8 { client?.urlProtocol(self, didLoad: Data([byte])) }
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
