import Foundation
import SwiftOpenAI

/// Opts into provider-supplied summaries without changing the selected reasoning effort.
/// Unknown models and compatible endpoints retain their existing Chat Completions path.
struct ThinkingSummaryRequest {
    enum Format { case openAIResponses, geminiGenerateContent, chatCompletions, anthropicMessages }

    let format: Format
    let request: URLRequest

    static func make(parameters: ChatCompletionParameters, baseURL: String, apiKey: String) throws -> Self? {
        let body = try JSONSerialization.jsonObject(with: JSONEncoder().encode(parameters)) as? [String: Any] ?? [:]
        return try make(body: body, baseURL: baseURL, apiKey: apiKey)
    }

    static func make(body: [String: Any], baseURL: String, apiKey: String) throws -> Self? {
        if OpenRouterReasoningAdapter.isOpenRouter(baseURL: baseURL) {
            var body = body
            body["stream"] = true
            return Self(format: .chatCompletions, request: try OpenRouterReasoningAdapter.makeRequest(
                body: body, baseURL: baseURL, apiKey: apiKey, includeThinking: true
            ))
        }
        guard let model = body["model"] as? String,
              !ModelEffortSupport.levels(baseURL: baseURL, model: model).isEmpty,
              body["reasoning_effort"] as? String != "none" else { return nil }
        let effort = body["reasoning_effort"] as? String
        let host = URL(string: baseURL)?.host?.lowercased()
        let format: Format
        if host == "api.openai.com" {
            // Older o1/o3-mini models don't expose the summaries used here.
            guard model.hasPrefix("gpt-")
                    || model == "o3" || model.hasPrefix("o3-20")
                    || model == "o4-mini" || model.hasPrefix("o4-mini-20") else { return nil }
            format = .openAIResponses
        } else if host == "generativelanguage.googleapis.com" {
            format = .geminiGenerateContent
        } else {
            return nil
        }

        var supported = Set(["model", "messages", "stream", "reasoning_effort", "max_tokens", "max_completion_tokens", "temperature", "top_p"])
        if format == .geminiGenerateContent { supported.insert("stop") }
        if let unsupported = body.keys.sorted().first(where: { !supported.contains($0) }) {
            throw CompanionError.invalidArgument("Option '\(unsupported)' cannot be combined with --thinking for this model in Tomo.")
        }
        let messages = body["messages"] as? [[String: Any]] ?? []
        let url: URL
        var native: [String: Any]
        switch format {
        case .chatCompletions, .anthropicMessages:
            throw OpenAIServiceError.apiError(message: "This request requires its own request adapter.")
        case .openAIResponses:
            url = try LocalAPIEndpointBuilder.chatCompletionsURL(baseURL: baseURL)
                .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("responses")
            let input = try messages.map { message -> [String: Any] in
                let role = message["role"] as? String ?? "user"
                if let text = message["content"] as? String {
                    return ["role": role, "content": text]
                }
                let parts = try (message["content"] as? [[String: Any]] ?? []).map { part -> [String: Any] in
                    if let text = part["text"] as? String {
                        return ["type": role == "assistant" ? "output_text" : "input_text", "text": text]
                    }
                    if let image = part["image_url"] as? [String: Any], let url = image["url"] as? String {
                        return ["type": "input_image", "image_url": url, "detail": image["detail"] ?? "auto"]
                    }
                    throw OpenAIServiceError.apiError(message: "Unsupported content in OpenAI summary request.")
                }
                return ["role": role, "content": parts]
            }
            var reasoning = ["summary": "auto"]
            reasoning["effort"] = effort
            native = ["model": model, "input": input, "stream": true, "store": false, "reasoning": reasoning]
            native["max_output_tokens"] = body["max_completion_tokens"] ?? body["max_tokens"]
            native["temperature"] = body["temperature"]
            native["top_p"] = body["top_p"]
        case .geminiGenerateContent:
            url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(model):streamGenerateContent?alt=sse")!
            var system: [[String: Any]] = []
            var contents: [[String: Any]] = []
            for message in messages {
                let role = message["role"] as? String ?? "user"
                let parts: [[String: Any]]
                if let text = message["content"] as? String {
                    parts = [["text": text]]
                } else {
                    parts = try (message["content"] as? [[String: Any]] ?? []).map { part in
                        if let text = part["text"] as? String { return ["text": text] }
                        if let image = part["image_url"] as? [String: Any], let url = image["url"] as? String,
                           url.hasPrefix("data:"), let separator = url.range(of: ";base64,") {
                            return ["inlineData": [
                                "mimeType": String(url[url.index(url.startIndex, offsetBy: 5)..<separator.lowerBound]),
                                "data": String(url[separator.upperBound...]),
                            ]]
                        }
                        throw OpenAIServiceError.apiError(message: "Gemini summary requests require inline image data.")
                    }
                }
                if role == "system" || role == "developer" { system.append(contentsOf: parts) }
                else { contents.append(["role": role == "assistant" ? "model" : "user", "parts": parts]) }
            }
            var thinking: [String: Any] = ["includeThoughts": true]
            if let effort = effort {
                if model.hasPrefix("gemini-2.5-") {
                    let budgets = ["minimal": 1_024, "low": 1_024, "medium": 8_192, "high": 24_576]
                    thinking["thinkingBudget"] = budgets[effort]
                } else {
                    thinking["thinkingLevel"] = effort
                }
            }
            var generation: [String: Any] = ["thinkingConfig": thinking]
            generation["maxOutputTokens"] = body["max_completion_tokens"] ?? body["max_tokens"]
            generation["temperature"] = body["temperature"]
            generation["topP"] = body["top_p"]
            if let stop = body["stop"] as? String { generation["stopSequences"] = [stop] }
            else if let stops = body["stop"] as? [String] { generation["stopSequences"] = stops }
            else if body["stop"] != nil {
                throw CompanionError.invalidArgument("Option 'stop' must be a string or an array of strings.")
            }
            native = ["contents": contents, "generationConfig": generation]
            if !system.isEmpty { native["systemInstruction"] = ["parts": system] }
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 600
        request.httpBody = try JSONSerialization.data(withJSONObject: native)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        switch format {
        case .openAIResponses, .chatCompletions, .anthropicMessages: request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        case .geminiGenerateContent: request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        }
        return Self(format: format, request: request)
    }

    /// An account/model can deny summaries while still allowing answers. Retry only a
    /// summary-specific rejection before streaming starts, retaining the requested effort.
    func withoutUnavailableSummary(status: Int, error: [String: Any]) throws -> URLRequest? {
        guard format == .openAIResponses, [400, 403].contains(status) else { return nil }
        let message = (error["message"] as? String ?? "").lowercased()
        guard error["param"] as? String == "reasoning.summary"
                || message.contains("reasoning.summary") || message.contains("reasoning summar") else { return nil }
        var body = try JSONSerialization.jsonObject(with: request.httpBody ?? Data()) as? [String: Any] ?? [:]
        var reasoning = body["reasoning"] as? [String: String] ?? [:]
        reasoning.removeValue(forKey: "summary")
        body["reasoning"] = reasoning.isEmpty ? nil : reasoning
        var fallback = request
        fallback.httpBody = try JSONSerialization.data(withJSONObject: body)
        return fallback
    }
}

/// Normalizes visible thinking summaries and answer deltas into the app's stream format.
struct ThinkingSummaryParser {
    let format: ThinkingSummaryRequest.Format
    private(set) var finished = false
    private var hasThinking = false
    private var newSummaryPart = false
    private var seenChoices: Set<Int> = []
    private var completedChoices: Set<Int> = []

    var completedAtEndOfFile: Bool {
        finished || (format == .chatCompletions && !seenChoices.isEmpty && seenChoices.isSubset(of: completedChoices))
    }

    init(format: ThinkingSummaryRequest.Format) {
        self.format = format
    }

    mutating func consumeDoneMarker() {
        if format == .chatCompletions { finished = true }
    }

    mutating func chunks(_ object: [String: Any]) throws -> [ChatCompletionChunkObject] {
        if let error = object["error"] as? [String: Any] {
            throw OpenAIServiceError.apiError(message: error["message"] as? String ?? "The provider returned an error.")
        }
        switch format {
        case .chatCompletions:
            for choice in object["choices"] as? [[String: Any]] ?? [] {
                let index = choice["index"] as? Int ?? 0
                seenChoices.insert(index)
                if let reason = choice["finish_reason"] as? String, !reason.isEmpty {
                    completedChoices.insert(index)
                }
            }
            let normalized = ChatCompletionsAdapter.normalized(object, key: "delta")
            return [try JSONDecoder().decode(ChatCompletionChunkObject.self, from: JSONSerialization.data(withJSONObject: normalized))]
        case .anthropicMessages:
            if object["type"] as? String == "message_stop" { finished = true; return [] }
            guard let object = try AnthropicEffortAdapter.chunk(object) else { return [] }
            return [try JSONDecoder().decode(ChatCompletionChunkObject.self, from: JSONSerialization.data(withJSONObject: object))]
        case .openAIResponses:
            switch object["type"] as? String {
            case "response.reasoning_summary_part.added":
                newSummaryPart = hasThinking
            case "response.reasoning_summary_text.delta":
                guard let text = object["delta"] as? String, !text.isEmpty else { return [] }
                let separator = newSummaryPart ? "\n\n" : ""
                hasThinking = true
                newSummaryPart = false
                return [try chunk(thinking: separator + text)]
            case "response.output_text.delta", "response.refusal.delta":
                return [try chunk(answer: object["delta"] as? String ?? "")]
            case "response.completed":
                finished = true
                if let response = object["response"] as? [String: Any], let usage = response["usage"] as? [String: Any] {
                    return [try usageChunk(input: usage["input_tokens"] as? Int, output: usage["output_tokens"] as? Int)]
                }
            case "response.failed", "response.incomplete", "error":
                let response = object["response"] as? [String: Any]
                let error = response?["error"] as? [String: Any]
                let reason = (response?["incomplete_details"] as? [String: Any])?["reason"] as? String
                throw OpenAIServiceError.apiError(message: error?["message"] as? String
                    ?? object["message"] as? String ?? "OpenAI's response did not complete\(reason.map { ": \($0)" } ?? ""). Please retry.")
            default: break
            }
            return []
        case .geminiGenerateContent:
            if let feedback = object["promptFeedback"] as? [String: Any], let reason = feedback["blockReason"] as? String {
                throw OpenAIServiceError.apiError(message: "Gemini could not answer this prompt (\(reason)).")
            }
            var chunks: [ChatCompletionChunkObject] = []
            if let usage = object["usageMetadata"] as? [String: Any] {
                let answerTokens = usage["candidatesTokenCount"] as? Int
                let thinkingTokens = usage["thoughtsTokenCount"] as? Int
                let outputTokens = answerTokens == nil && thinkingTokens == nil ? nil : (answerTokens ?? 0) + (thinkingTokens ?? 0)
                chunks.append(try usageChunk(input: usage["promptTokenCount"] as? Int, output: outputTokens))
            }
            guard let candidate = (object["candidates"] as? [[String: Any]])?.first else { return chunks }
            let content = candidate["content"] as? [String: Any]
            let parts = content?["parts"] as? [[String: Any]] ?? []
            chunks += try parts.compactMap { part -> ChatCompletionChunkObject? in
                guard let text = part["text"] as? String, !text.isEmpty else { return nil }
                return try (part["thought"] as? Bool == true) ? chunk(thinking: text) : chunk(answer: text)
            }
            if let reason = candidate["finishReason"] as? String {
                guard reason == "STOP" else {
                    throw OpenAIServiceError.apiError(message: "Gemini's response stopped (\(reason)). Please retry.")
                }
                finished = true
            }
            return chunks
        }
    }

    private func chunk(answer: String? = nil, thinking: String? = nil) throws -> ChatCompletionChunkObject {
        var delta: [String: String] = [:]
        delta["content"] = answer
        delta["reasoning_content"] = thinking
        return try JSONDecoder().decode(ChatCompletionChunkObject.self, from: JSONSerialization.data(
            withJSONObject: ["choices": [["index": 0, "delta": delta]]]
        ))
    }

    private func usageChunk(input: Int?, output: Int?) throws -> ChatCompletionChunkObject {
        var usage: [String: Int] = [:]
        usage["prompt_tokens"] = input
        usage["completion_tokens"] = output
        return try JSONDecoder().decode(ChatCompletionChunkObject.self, from: JSONSerialization.data(withJSONObject: ["usage": usage]))
    }
}

final class ThinkingSummaryStreamService: @unchecked Sendable {
    static let shared = ThinkingSummaryStreamService()
    private let session: URLSession

    init(session: URLSession? = nil) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 600
        configuration.timeoutIntervalForResource = 3_600
        self.session = session ?? URLSession(configuration: configuration)
    }

    func chatCompletions(_ request: URLRequest) async throws -> ChatCompletionObject {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        if let error = object?["error"] as? [String: Any] {
            throw OpenAIServiceError.apiError(message: error["message"] as? String ?? "The provider returned an error.")
        }
        guard (200..<300).contains(http.statusCode) else {
            throw OpenAIServiceError.apiError(message: "The provider returned HTTP \(http.statusCode).")
        }
        guard object != nil else {
            throw OpenAIServiceError.apiError(message: "The provider returned invalid JSON.")
        }
        return try JSONDecoder().decode(ChatCompletionObject.self, from: JSONSerialization.data(
            withJSONObject: ChatCompletionsAdapter.completionObject(data)
        ))
    }

    func stream(_ summaryRequest: ThinkingSummaryRequest) -> AsyncThrowingStream<ChatCompletionChunkObject, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    var request = summaryRequest.request
                    var retried = false
                    while true {
                        let (bytes, response) = try await session.bytes(for: request)
                        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
                        if !(200..<300).contains(http.statusCode) {
                            var data = Data()
                            for try await byte in bytes {
                                guard data.count < 32_768 else { break }
                                data.append(byte)
                            }
                            let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
                            let error = object?["error"] as? [String: Any] ?? [:]
                            if !retried, let fallback = try summaryRequest.withoutUnavailableSummary(status: http.statusCode, error: error) {
                                request = fallback
                                retried = true
                                try Task.checkCancellation()
                                continue
                            }
                            throw OpenAIServiceError.apiError(message: error["message"] as? String ?? "The provider returned HTTP \(http.statusCode).")
                        }
                        if summaryRequest.format == .chatCompletions,
                           http.value(forHTTPHeaderField: "Content-Type")?.lowercased().contains("application/json") == true {
                            var data = Data()
                            for try await byte in bytes {
                                guard data.count < 32 * 1_024 * 1_024 else {
                                    throw CompanionError.protocolFailure("The provider response exceeded 32 MB.")
                                }
                                data.append(byte)
                            }
                            let object = try ChatCompletionsAdapter.completionObject(data)
                            continuation.yield(try ChatCompletionsAdapter.completionChunk(object))
                            continuation.finish()
                            break
                        }
                        var parser = ThinkingSummaryParser(format: summaryRequest.format)
                        var events = ServerSentEventDecoder()
                        for try await byte in bytes {
                            try Task.checkCancellation()
                            guard let payload = try events.append(byte) else { continue }
                            if payload.trimmingCharacters(in: .whitespacesAndNewlines) == "[DONE]" {
                                parser.consumeDoneMarker()
                                break
                            }
                            guard !payload.isEmpty else { continue }
                            let object = try JSONSerialization.jsonObject(with: Data(payload.utf8)) as? [String: Any] ?? [:]
                            for chunk in try parser.chunks(object) { continuation.yield(chunk) }
                            if parser.finished { break }
                        }
                        guard parser.completedAtEndOfFile else {
                            throw OpenAIServiceError.apiError(message: "The response ended before it completed. Please retry.")
                        }
                        continuation.finish()
                        break
                    }
                } catch { continuation.finish(throwing: error) }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
