import Foundation
import SwiftOpenAI

/// Native Messages requests are necessary: Anthropic ignores reasoning_effort on /chat/completions.
/// The app currently sends text and images, so normalize those responses to its existing chat types.
enum AnthropicEffortAdapter {
    static func makeRequest(
        body: [String: Any], chatCompletionsURL: URL, apiKey: String, effort: ReasoningEffort?,
        includeThinking: Bool = false, catalog: AnthropicModelCatalog = .shared
    ) throws -> URLRequest {
        let supported = Set(["model", "messages", "stream", "reasoning_effort", "max_tokens",
                             "max_completion_tokens", "temperature", "top_p", "stop"])
        if let unsupported = body.keys.sorted().first(where: { !supported.contains($0) }) {
            throw OpenAIServiceError.apiError(message: "Option '\(unsupported)' is not supported by Tomo's Claude effort adapter.")
        }
        guard let model = body["model"] as? String,
              let messages = body["messages"] as? [[String: Any]] else {
            throw OpenAIServiceError.apiError(message: "Claude requires a model and messages.")
        }
        if let effort {
            try ModelEffortSupport.validate(effort, baseURL: chatCompletionsURL.absoluteString, model: model, anthropicCatalog: catalog)
        }
        var system: [String] = []
        var conversation: [[String: Any]] = []
        for message in messages {
            let role = message["role"] as? String ?? ""
            if role == "system" || role == "developer" {
                if let text = message["content"] as? String { system.append(text) }
                else if let parts = message["content"] as? [[String: Any]] {
                    system.append(parts.compactMap { $0["text"] as? String }.joined(separator: "\n"))
                }
                continue
            }
            guard ["user", "assistant"].contains(role), message["tool_calls"] == nil else {
                throw OpenAIServiceError.apiError(message: "Claude effort requests in Tomo support text and image conversations.")
            }
            let content: Any
            if let text = message["content"] as? String {
                content = text
            } else if let parts = message["content"] as? [[String: Any]] {
                content = try parts.map { part -> [String: Any] in
                    if part["type"] as? String == "text", let text = part["text"] as? String {
                        return ["type": "text", "text": text]
                    }
                    if part["type"] as? String == "image_url",
                       let image = part["image_url"] as? [String: Any], let url = image["url"] as? String {
                        if url.hasPrefix("data:"), let separator = url.range(of: ";base64,") {
                            return ["type": "image", "source": [
                                "type": "base64",
                                "media_type": String(url[url.index(url.startIndex, offsetBy: 5)..<separator.lowerBound]),
                                "data": String(url[separator.upperBound...]),
                            ]]
                        }
                        if let parsed = URL(string: url), ["https", "http"].contains(parsed.scheme) {
                            return ["type": "image", "source": ["type": "url", "url": url]]
                        }
                    }
                    throw OpenAIServiceError.apiError(message: "Unsupported content in Claude effort request.")
                }
            } else {
                throw OpenAIServiceError.apiError(message: "Claude message content is missing.")
            }
            conversation.append(["role": role, "content": content])
        }
        var native: [String: Any] = [
            "model": model, "messages": conversation,
            "stream": body["stream"] as? Bool ?? false,
            "max_tokens": body["max_completion_tokens"] ?? body["max_tokens"] ?? 16_000,
        ]
        if let effort { native["output_config"] = ["effort": effort.rawValue] }
        if !system.isEmpty { native["system"] = system.joined(separator: "\n") }
        // Opus 4.5 has effort but no adaptive thinking. Its effort applies to visible output.
        if ModelEffortSupport.anthropicSupportsAdaptiveThinking(model: model, catalog: catalog) {
            native["thinking"] = ["type": "adaptive", "display": includeThinking ? "summarized" : "omitted"]
        }
        for name in ["temperature", "top_p"] {
            if body[name] != nil, native["thinking"] != nil {
                throw OpenAIServiceError.apiError(message: "Option '\(name)' cannot be combined with Claude adaptive thinking in Tomo.")
            }
            native[name] = body[name]
        }
        if let stop = body["stop"] as? String { native["stop_sequences"] = [stop] }
        else if let stops = body["stop"] as? [String] { native["stop_sequences"] = stops }

        let url = chatCompletionsURL.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("messages")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 600
        request.httpBody = try JSONSerialization.data(withJSONObject: native)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue((body["stream"] as? Bool == true) ? "text/event-stream" : "application/json", forHTTPHeaderField: "Accept")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        return request
    }

    static func completion(_ object: [String: Any]) throws -> [String: Any] {
        try checkError(object)
        guard let blocks = object["content"] as? [[String: Any]] else {
            throw OpenAIServiceError.apiError(message: "Claude returned an invalid message.")
        }
        let text = blocks.filter { $0["type"] as? String == "text" }
            .compactMap { $0["text"] as? String }.joined()
        let thinking = blocks.filter { $0["type"] as? String == "thinking" }
            .compactMap { $0["thinking"] as? String }.joined(separator: "\n\n")
        if text.isEmpty, object["stop_reason"] as? String == "max_tokens" {
            throw OpenAIServiceError.apiError(message: "Claude reached the output limit while thinking. Try a lower effort level or a larger max_tokens value.")
        }
        var result: [String: Any] = [
            "choices": [["index": 0, "message": ["role": "assistant", "content": text, "reasoning_content": thinking]]],
        ]
        result["id"] = object["id"]
        result["model"] = object["model"]
        result["usage"] = usage(object["usage"] as? [String: Any])
        return result
    }

    static func chunk(_ object: [String: Any]) throws -> [String: Any]? {
        try checkError(object)
        switch object["type"] as? String {
        case "content_block_start":
            guard let block = object["content_block"] as? [String: Any],
                  block["type"] as? String == "thinking", let text = block["thinking"] as? String,
                  !text.isEmpty else { return nil }
            return ["choices": [["index": 0, "delta": ["reasoning_content": text]]]]
        case "content_block_delta":
            guard let delta = object["delta"] as? [String: Any] else { return nil }
            if delta["type"] as? String == "thinking_delta", let thinking = delta["thinking"] as? String {
                return ["choices": [["index": 0, "delta": ["reasoning_content": thinking]]]]
            }
            if delta["type"] as? String == "text_delta", let text = delta["text"] as? String {
                return ["choices": [["index": 0, "delta": ["content": text]]]]
            }
            return nil
        case "message_start":
            let message = object["message"] as? [String: Any]
            return ["usage": usage(message?["usage"] as? [String: Any])]
        case "message_delta":
            if let delta = object["delta"] as? [String: Any], delta["stop_reason"] as? String == "max_tokens" {
                throw OpenAIServiceError.apiError(message: "Claude reached the output limit. Try a lower effort level or a larger max_tokens value.")
            }
            return ["usage": usage(object["usage"] as? [String: Any])]
        default: return nil
        }
    }

    private static func usage(_ usage: [String: Any]?) -> [String: Any] {
        var result: [String: Any] = [:]
        result["prompt_tokens"] = usage?["input_tokens"]
        result["completion_tokens"] = usage?["output_tokens"]
        return result
    }

    private static func checkError(_ object: [String: Any]) throws {
        if let error = object["error"] as? [String: Any] {
            throw OpenAIServiceError.apiError(message: error["message"] as? String ?? "Claude returned an error.")
        }
    }
}

final class AnthropicEffortService: @unchecked Sendable {
    static let shared = AnthropicEffortService()
    private let session: URLSession

    init(session: URLSession? = nil) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 600
        configuration.timeoutIntervalForResource = 3_600
        self.session = session ?? URLSession(configuration: configuration)
    }

    func chat(_ request: URLRequest) async throws -> ChatCompletionObject {
        let (data, response) = try await session.data(for: request)
        try validate(response, data: data)
        let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
        return try JSONDecoder().decode(ChatCompletionObject.self, from: JSONSerialization.data(
            withJSONObject: AnthropicEffortAdapter.completion(object)
        ))
    }

    func stream(_ request: URLRequest) -> AsyncThrowingStream<ChatCompletionChunkObject, Error> {
        ThinkingSummaryStreamService(session: session).stream(.init(format: .anthropicMessages, request: request))
    }

    private func validate(_ response: URLResponse, data: Data) throws {
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        guard (200..<300).contains(http.statusCode) else {
            let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            let error = object?["error"] as? [String: Any]
            throw OpenAIServiceError.apiError(message: error?["message"] as? String ?? "Claude returned HTTP \(http.statusCode).")
        }
    }
}
