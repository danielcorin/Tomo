import Foundation

enum OpenRouterReasoningAdapter {
    static func isOpenRouter(baseURL: String) -> Bool {
        URL(string: baseURL)?.host?.lowercased() == "openrouter.ai"
    }

    static func makeRequest(
        body: [String: Any], baseURL: String, apiKey: String, includeThinking: Bool,
        catalog: OpenRouterModelCatalog = .shared
    ) throws -> URLRequest {
        var body = body
        if let raw = body["reasoning"], !(raw is [String: Any]) {
            throw CompanionError.invalidArgument("OpenRouter's reasoning option must be a JSON object.")
        }
        var reasoning = body["reasoning"] as? [String: Any] ?? [:]
        if let effort = body.removeValue(forKey: "reasoning_effort") {
            guard reasoning["effort"] == nil, reasoning["max_tokens"] == nil, reasoning["enabled"] == nil else {
                throw CompanionError.invalidArgument("Use reasoning_effort or a reasoning object to configure OpenRouter, not both.")
            }
            reasoning["effort"] = effort
        }
        if let raw = reasoning["effort"] {
            guard let value = raw as? String, let effort = ReasoningEffort(rawValue: value) else {
                throw CompanionError.invalidArgument("OpenRouter effort must be a nonempty effort name accepted by the model.")
            }
            if let model = body["model"] as? String, let capability = catalog.model(model) {
                guard capability.efforts.contains(effort) else {
                    throw CompanionError.invalidArgument("Effort '\(value)' is not supported for \(model) on OpenRouter. Choose Default or a supported level.")
                }
            }
        }
        if reasoning["effort"] != nil, reasoning["max_tokens"] != nil {
            throw CompanionError.invalidArgument("OpenRouter accepts reasoning effort or a reasoning token budget, not both.")
        }
        if let model = body["model"] as? String, catalog.model(model)?.mandatory == true,
           reasoning["enabled"] as? Bool == false {
            throw CompanionError.invalidArgument("Reasoning cannot be disabled for \(model) on OpenRouter.")
        }
        // Preserve defaults and explicit CLI reasoning settings. Excluding text is independent
        // of how much the model thinks; merely showing thinking must not enable extra effort.
        if let legacy = body.removeValue(forKey: "include_reasoning") {
            guard let include = legacy as? Bool else {
                throw CompanionError.invalidArgument("OpenRouter's include_reasoning option must be true or false.")
            }
            if reasoning["exclude"] == nil { reasoning["exclude"] = !include }
        }
        if reasoning["exclude"] == nil {
            reasoning["exclude"] = !includeThinking
        }
        if !reasoning.isEmpty { body["reasoning"] = reasoning }

        return try ChatCompletionsAdapter.makeRequest(body: body, baseURL: baseURL, apiKey: apiKey)
    }

}
