import AppKit
import Foundation
import SwiftOpenAI

final class TomoInferenceService: @unchecked Sendable {
    static let shared = TomoInferenceService()

    private let session: URLSession
    private let openRouterCatalog: OpenRouterModelCatalog
    private let anthropicCatalog: AnthropicModelCatalog

    init(session: URLSession? = nil, openRouterCatalog: OpenRouterModelCatalog = .shared, anthropicCatalog: AnthropicModelCatalog? = nil) {
        self.openRouterCatalog = openRouterCatalog
        self.anthropicCatalog = anthropicCatalog ?? session.map { AnthropicModelCatalog(session: $0) } ?? .shared
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 600
        configuration.timeoutIntervalForResource = 3_600
        configuration.httpAdditionalHeaders = ["Accept-Encoding": "identity"]
        self.session = session ?? URLSession(configuration: configuration)
    }

    func responses(
        requestID: UUID,
        prompt: TomoPromptInput,
        resolvedModel: TomoResolvedModel,
        systemPrompt: String,
        personaName: String?
    ) -> AsyncThrowingStream<TomoResponse, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let startedAt = Date()
                    if OpenRouterReasoningAdapter.isOpenRouter(baseURL: resolvedModel.provider.baseURL) {
                        await openRouterCatalog.refreshIfNeeded()
                        try Task.checkCancellation()
                    } else if ModelEffortSupport.isAnthropic(baseURL: resolvedModel.provider.baseURL) {
                        await anthropicCatalog.refreshIfNeeded(apiKey: resolvedModel.configuration.apiKey, model: resolvedModel.model)
                        try Task.checkCancellation()
                    }
                    let prepared = try Self.prepareRequest(
                        prompt: prompt,
                        resolvedModel: resolvedModel,
                        systemPrompt: systemPrompt,
                        openRouterCatalog: openRouterCatalog, anthropicCatalog: anthropicCatalog
                    )
                    if let format = prepared.streamFormat {
                        try await streamSummaryResponse(
                            ThinkingSummaryRequest(format: format, request: prepared.request),
                            requestID: requestID, resolvedModel: resolvedModel, personaName: personaName,
                            startedAt: startedAt, stream: prompt.stream, includeThinking: prompt.includeThinking == true,
                            continuation: continuation
                        )
                    } else {
                        try await completeResponse(
                            prepared.request,
                            includeThinking: prompt.includeThinking == true,
                            requestID: requestID,
                            resolvedModel: resolvedModel,
                            personaName: personaName,
                            startedAt: startedAt,
                            continuation: continuation
                        )
                    }
                } catch {
                    continuation.yield(.failure(id: requestID, error: error))
                    continuation.finish()
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    static func makeRequest(
        prompt: TomoPromptInput,
        resolvedModel: TomoResolvedModel,
        systemPrompt: String,
        openRouterCatalog: OpenRouterModelCatalog = .shared, anthropicCatalog: AnthropicModelCatalog = .shared
    ) throws -> URLRequest {
        try prepareRequest(prompt: prompt, resolvedModel: resolvedModel, systemPrompt: systemPrompt,
            openRouterCatalog: openRouterCatalog, anthropicCatalog: anthropicCatalog).request
    }

    private struct PreparedRequest {
        let request: URLRequest
        var streamFormat: ThinkingSummaryRequest.Format? = nil
    }

    private static func prepareRequest(
        prompt: TomoPromptInput,
        resolvedModel: TomoResolvedModel,
        systemPrompt: String,
        openRouterCatalog: OpenRouterModelCatalog, anthropicCatalog: AnthropicModelCatalog
    ) throws -> PreparedRequest {
        guard !resolvedModel.configuration.apiKey.isEmpty else {
            throw CompanionError.invalidArgument(
                "Provider '\(resolvedModel.provider.name)' does not have an API key configured."
            )
        }
        guard !prompt.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
            !prompt.attachments.isEmpty
        else {
            throw CompanionError.invalidArgument("A prompt or at least one image is required.")
        }

        var messages: [[String: Any]] = []
        if !systemPrompt.isEmpty {
            messages.append(["role": "system", "content": systemPrompt])
        }

        if prompt.attachments.isEmpty {
            messages.append(["role": "user", "content": prompt.text])
        } else {
            var content: [[String: Any]] = []
            if !prompt.text.isEmpty {
                content.append(["type": "text", "text": prompt.text])
            }
            for attachment in prompt.attachments {
                guard attachment.mediaType.lowercased().hasPrefix("image/") else {
                    throw CompanionError.invalidArgument(
                        "Attachment '\(attachment.name)' is not an image. Tomo supports image attachments."
                    )
                }
                guard !attachment.data.isEmpty else {
                    throw CompanionError.invalidArgument(
                        "Attachment '\(attachment.name)' is empty."
                    )
                }
                guard let image = NSImage(data: attachment.data), image.isValid else {
                    throw CompanionError.invalidArgument(
                        "Attachment '\(attachment.name)' is not a valid image."
                    )
                }
                let dataURL = "data:\(attachment.mediaType);base64,\(attachment.data.base64EncodedString())"
                content.append([
                    "type": "image_url",
                    "image_url": ["url": dataURL, "detail": "low"],
                ])
            }
            messages.append(["role": "user", "content": content])
        }

        var body: [String: Any] = [
            "model": resolvedModel.model,
            "messages": messages,
            "stream": prompt.stream,
        ]
        // Explicit CLI options take precedence over the saved per-model selection.
        let explicitReasoning = prompt.options["reasoning"].map(Self.jsonValue) as? [String: Any]
        let overridesEffort = ["effort", "max_tokens", "enabled"].contains { explicitReasoning?[$0] != nil }
        if let effort = resolvedModel.provider.effort(for: resolvedModel.model, anthropicCatalog: anthropicCatalog),
           prompt.options["thinking"] == nil, prompt.options["extra_body"] == nil,
           !overridesEffort {
            body["reasoning_effort"] = effort.rawValue
        }
        for (name, value) in prompt.options {
            guard !["model", "messages", "stream"].contains(name) else {
                throw CompanionError.invalidArgument("Option '\(name)' is managed by Tomo.")
            }
            body[name] = Self.jsonValue(value)
        }

        if body["reasoning_effort"] as? String == "default" || body["reasoning_effort"] is NSNull {
            body.removeValue(forKey: "reasoning_effort")
        }
        if OpenRouterReasoningAdapter.isOpenRouter(baseURL: resolvedModel.provider.baseURL) {
            let request = try OpenRouterReasoningAdapter.makeRequest(
                body: body, baseURL: resolvedModel.provider.baseURL, apiKey: resolvedModel.configuration.apiKey,
                includeThinking: prompt.includeThinking == true, catalog: openRouterCatalog
            )
            return PreparedRequest(request: request, streamFormat: prompt.stream ? .chatCompletions : nil)
        }
        let host = URL(string: resolvedModel.provider.baseURL)?.host?.lowercased() ?? ""
        var selectedEffort: ReasoningEffort?
        if let raw = body["reasoning_effort"],
           ["api.openai.com", "generativelanguage.googleapis.com", "api.anthropic.com"].contains(host) {
            guard let value = raw as? String, let effort = ReasoningEffort(rawValue: value) else {
                throw CompanionError.invalidArgument("reasoning_effort must be a supported effort level or default.")
            }
            try ModelEffortSupport.validate(effort, baseURL: resolvedModel.provider.baseURL, model: resolvedModel.model, anthropicCatalog: anthropicCatalog)
            selectedEffort = effort
        }
        let includeThinking = prompt.includeThinking == true
        if includeThinking, let summary = try ThinkingSummaryRequest.make(
            body: body, baseURL: resolvedModel.provider.baseURL, apiKey: resolvedModel.configuration.apiKey
        ) {
            return PreparedRequest(request: summary.request, streamFormat: summary.format)
        }
        let defaultThinking = ModelEffortSupport.anthropicThinksByDefault(baseURL: resolvedModel.provider.baseURL, model: resolvedModel.model)
        if ModelEffortSupport.isAnthropic(baseURL: resolvedModel.provider.baseURL),
           selectedEffort != nil || (includeThinking && defaultThinking) {
            return PreparedRequest(request: try AnthropicEffortAdapter.makeRequest(
                body: body, chatCompletionsURL: resolvedModel.configuration.chatCompletionsURL,
                apiKey: resolvedModel.configuration.apiKey, effort: selectedEffort, includeThinking: includeThinking, catalog: anthropicCatalog
            ), streamFormat: prompt.stream ? .anthropicMessages : nil)
        }

        let request = try ChatCompletionsAdapter.makeRequest(
            body: body, baseURL: resolvedModel.provider.baseURL, apiKey: resolvedModel.configuration.apiKey
        )
        return PreparedRequest(request: request, streamFormat: prompt.stream ? .chatCompletions : nil)
    }

    private func streamSummaryResponse(
        _ request: ThinkingSummaryRequest,
        requestID: UUID,
        resolvedModel: TomoResolvedModel,
        personaName: String?,
        startedAt: Date,
        stream: Bool,
        includeThinking: Bool,
        continuation: AsyncThrowingStream<TomoResponse, Error>.Continuation
    ) async throws {
        var text = ""
        var thinking = ""
        var inputTokens: Int?
        var outputTokens: Int?
        for try await chunk in ThinkingSummaryStreamService(session: session).stream(request) {
            try Task.checkCancellation()
            let delta = chunk.choices?.first?.delta
            if includeThinking, let summary = delta?.reasoningContent, !summary.isEmpty {
                thinking += summary
                if stream { continuation.yield(TomoResponse(id: requestID, success: true, thinkingChunk: summary, isFinal: false)) }
            }
            if let answer = delta?.content, !answer.isEmpty {
                text += answer
                if stream { continuation.yield(TomoResponse(id: requestID, success: true, outputChunk: answer, isFinal: false)) }
            }
            inputTokens = chunk.usage?.promptTokens ?? inputTokens
            outputTokens = chunk.usage?.completionTokens ?? outputTokens
        }
        continuation.yield(finalResponse(
            requestID: requestID, text: text, resolvedModel: resolvedModel, personaName: personaName,
            startedAt: startedAt, inputTokens: inputTokens, outputTokens: outputTokens,
            thinking: thinking.isEmpty ? nil : thinking
        ))
        continuation.finish()
    }

    private func completeResponse(
        _ request: URLRequest,
        includeThinking: Bool,
        requestID: UUID,
        resolvedModel: TomoResolvedModel,
        personaName: String?,
        startedAt: Date,
        continuation: AsyncThrowingStream<TomoResponse, Error>.Continuation
    ) async throws {
        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw CompanionError.unavailable("The provider returned an invalid response.")
        }
        guard (200 ..< 300).contains(httpResponse.statusCode) else {
            throw CompanionError.unavailable(Self.providerError(data, status: httpResponse.statusCode))
        }
        let parsed = try Self.parseCompletion(data, isNativeAnthropic: request.value(forHTTPHeaderField: "anthropic-version") != nil)
        continuation.yield(finalResponse(
            requestID: requestID,
            text: parsed.text,
            resolvedModel: resolvedModel,
            personaName: personaName,
            startedAt: startedAt,
            inputTokens: parsed.inputTokens,
            outputTokens: parsed.outputTokens,
            thinking: includeThinking ? parsed.thinking : nil
        ))
        continuation.finish()
    }

    private func finalResponse(
        requestID: UUID,
        text: String,
        resolvedModel: TomoResolvedModel,
        personaName: String?,
        startedAt: Date,
        inputTokens: Int?,
        outputTokens: Int?,
        thinking: String? = nil
    ) -> TomoResponse {
        TomoResponse(
            id: requestID,
            success: true,
            inference: TomoInferenceResult(
                text: text,
                model: resolvedModel.identifier,
                provider: resolvedModel.provider.name,
                persona: personaName,
                durationMilliseconds: Int(Date().timeIntervalSince(startedAt) * 1_000),
                inputTokens: inputTokens,
                outputTokens: outputTokens,
                thinking: thinking
            )
        )
    }

    private static func parseCompletion(_ data: Data, isNativeAnthropic: Bool) throws ->
        (text: String, inputTokens: Int?, outputTokens: Int?, thinking: String?)
    {
        guard var object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw CompanionError.protocolFailure("The provider returned invalid JSON.")
        }
        if isNativeAnthropic {
            object = try AnthropicEffortAdapter.completion(object)
        }
        object = try ChatCompletionsAdapter.completionObject(object)
        let text = content(in: object, key: "message") ?? ""
        let usage = object["usage"] as? [String: Any]
        return (
            text,
            usage?["prompt_tokens"] as? Int,
            usage?["completion_tokens"] as? Int,
            content(in: object, key: "message", field: "reasoning_content").flatMap { $0.isEmpty ? nil : $0 }
        )
    }

    private static func content(in object: [String: Any], key: String, field: String = "content") -> String? {
        guard let choices = object["choices"] as? [[String: Any]],
              let first = choices.first,
              let container = first[key] as? [String: Any]
        else { return nil }
        if let content = container[field] as? String {
            return content
        }
        if let parts = container[field] as? [[String: Any]] {
            return parts.compactMap { $0["text"] as? String }.joined()
        }
        return nil
    }

    private static func errorMessage(in object: [String: Any]) -> String? {
        if let error = object["error"] as? [String: Any],
           let message = error["message"] as? String {
            return message
        }
        return nil
    }

    private static func providerError(_ data: Data, status: Int) -> String {
        if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let message = errorMessage(in: object) {
            return "Provider error (HTTP \(status)): \(message)"
        }
        let body = String(data: data.prefix(2_048), encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return body?.isEmpty == false
            ? "Provider error (HTTP \(status)): \(body!)"
            : "Provider error (HTTP \(status))."
    }

    private static func jsonValue(_ raw: String) -> Any {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let data = trimmed.data(using: .utf8),
           let value = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) {
            return value
        }
        return raw
    }
}
