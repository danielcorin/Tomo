import Foundation
import Combine

/// Shared names with room for new levels published by a capability API.
/// Equal names do not imply equal token budgets across providers.
struct ReasoningEffort: RawRepresentable, Hashable, Codable, Sendable {
    let rawValue: String

    static let none = Self("none")
    static let minimal = Self("minimal")
    static let low = Self("low")
    static let medium = Self("medium")
    static let high = Self("high")
    static let xhigh = Self("xhigh")
    static let max = Self("max")
    static let standardLevels: [Self] = [.none, .minimal, .low, .medium, .high, .xhigh, .max]

    private init(_ value: String) { rawValue = value }

    init?(rawValue: String) {
        guard !rawValue.isEmpty, rawValue != "default",
              rawValue == rawValue.trimmingCharacters(in: .whitespacesAndNewlines) else { return nil }
        self.rawValue = rawValue
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let rawValue = try container.decode(String.self)
        guard let effort = Self(rawValue: rawValue) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid reasoning effort.")
        }
        self = effort
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    var label: String {
        switch self {
        case .xhigh: return "Extra high"
        case .max: return "Maximum"
        default: return rawValue.capitalized
        }
    }
}

/// Capabilities are separate from UI, persistence, and request encoding.
/// Anthropic and OpenRouter use metadata; documented aliases provide offline fallback.
/// Sources: docs/model-effort.md (2026-09-07).
final class ModelEffortSupport: ObservableObject, @unchecked Sendable {
    static let shared = ModelEffortSupport()
    let objectWillChange = ObservableObjectPublisher()
    private var observations: [AnyCancellable] = []
    private init() {
        observations = [OpenRouterModelCatalog.shared.objectWillChange, AnthropicModelCatalog.shared.objectWillChange].map {
            $0.sink { [weak self] in self?.objectWillChange.send() }
        }
    }

    static func refreshIfNeeded(baseURL: String, apiKey: String? = nil, model: String? = nil, anthropicCatalog: AnthropicModelCatalog = .shared) async {
        if OpenRouterReasoningAdapter.isOpenRouter(baseURL: baseURL) {
            await OpenRouterModelCatalog.shared.refreshIfNeeded()
        } else if isAnthropic(baseURL: baseURL) {
            await anthropicCatalog.refreshIfNeeded(apiKey: apiKey, model: model)
        }
    }

    static func anthropicThinksByDefault(baseURL: String, model: String) -> Bool {
        // Discovery reports support, not the default state. Do not infer defaults for new models.
        isAnthropic(baseURL: baseURL) && !documentedLevels(baseURL: baseURL, model: model).isEmpty && !model.contains("-4-")
    }

    static func anthropicSupportsAdaptiveThinking(model: String, catalog: AnthropicModelCatalog = .shared) -> Bool {
        if let supported = catalog.model(model)?.adaptiveThinking { return supported }
        return !documentedLevels(baseURL: "https://api.anthropic.com/v1", model: model).isEmpty
            && !model.hasPrefix("claude-opus-4-5")
    }

    static func isAnthropic(baseURL: String) -> Bool {
        URL(string: baseURL)?.host?.lowercased() == "api.anthropic.com"
    }

    static func levels(baseURL: String, model: String, anthropicCatalog: AnthropicModelCatalog = .shared) -> [ReasoningEffort] {
        if OpenRouterReasoningAdapter.isOpenRouter(baseURL: baseURL) {
            return OpenRouterModelCatalog.shared.model(model)?.efforts ?? []
        }
        if isAnthropic(baseURL: baseURL), let efforts = anthropicCatalog.model(model)?.efforts { return efforts }
        return documentedLevels(baseURL: baseURL, model: model)
    }

    private static func documentedLevels(baseURL: String, model: String) -> [ReasoningEffort] {
        let model = model.lowercased()
        let standard: [ReasoningEffort] = [.low, .medium, .high]
        func matches(_ aliases: [String]) -> Bool {
            aliases.contains { alias in
                model == alias || model.range(
                    of: "^" + NSRegularExpression.escapedPattern(for: alias) + "-([0-9]{8}|[0-9]{4}-[0-9]{2}-[0-9]{2})$",
                    options: .regularExpression
                ) != nil
            }
        }
        switch URL(string: baseURL)?.host?.lowercased() {
        case "api.openai.com":
            if matches(["gpt-6-astra"]) { return standard + [.xhigh, .max] }
            if matches(["gpt-5.6-sol", "gpt-5.6-terra", "gpt-5.6-luna"]) {
                return [.none] + standard + [.xhigh, .max]
            }
            if matches(["gpt-5.2", "gpt-5.4", "gpt-5.5"]) { return [.none] + standard + [.xhigh] }
            if matches(["gpt-5.1"]) { return [.none] + standard }
            if matches(["gpt-5", "gpt-5-mini", "gpt-5-nano"]) { return [.minimal] + standard }
            if matches(["o1", "o3", "o3-mini", "o4-mini"]) { return standard }
        case "generativelanguage.googleapis.com":
            if matches(["gemini-3-pro-preview"]) { return [.low, .high] }
            if matches(["gemini-3.1-pro-preview", "gemini-3.7-flash", "gemini-3.8-flash", "gemini-2.5-pro"]) {
                return standard
            }
            if matches(["gemini-3-flash-preview", "gemini-3.1-flash-lite", "gemini-3.1-flash-lite-preview",
                        "gemini-3.5-flash", "gemini-3.5-flash-lite", "gemini-3.6-flash"]) {
                return [.minimal] + standard
            }
            if matches(["gemini-2.5-flash", "gemini-2.5-flash-lite"]) { return [.none] + standard }
        case "api.anthropic.com":
            if matches(["claude-opus-4-5"]) { return standard }
            if matches(["claude-opus-4-6", "claude-sonnet-4-6", "claude-mythos-preview"]) {
                return standard + [.max]
            }
            if matches(["claude-opus-4-7", "claude-opus-4-8", "claude-opus-5", "claude-sonnet-5",
                        "claude-fable-5", "claude-fable-5-1", "claude-mythos-5", "claude-mythos-5-1"]) {
                return standard + [.xhigh, .max]
            }
        default: break
        }
        return []
    }

    static func validate(_ effort: ReasoningEffort, baseURL: String, model: String, anthropicCatalog: AnthropicModelCatalog = .shared) throws {
        guard levels(baseURL: baseURL, model: model, anthropicCatalog: anthropicCatalog).contains(effort) else {
            throw OpenAIServiceError.apiError(message: "Effort '\(effort.rawValue)' is not supported for \(model) at this provider. Choose Default or a supported level.")
        }
    }
}

extension Provider {
    func effort(for model: String, anthropicCatalog: AnthropicModelCatalog = .shared) -> ReasoningEffort? {
        guard let raw = modelEfforts?[model], let effort = ReasoningEffort(rawValue: raw) else { return nil }
        if OpenRouterReasoningAdapter.isOpenRouter(baseURL: baseURL), OpenRouterModelCatalog.shared.model(model) == nil {
            // Preserve a saved selection while metadata loads; the request adapter validates it.
            return effort
        }
        if ModelEffortSupport.isAnthropic(baseURL: baseURL), anthropicCatalog.model(model)?.efforts == nil {
            // The first UI request can capture configuration before discovery finishes.
            // Keep the selection until the request validates it against refreshed capabilities.
            return effort
        }
        guard ModelEffortSupport.levels(baseURL: baseURL, model: model, anthropicCatalog: anthropicCatalog).contains(effort) else { return nil }
        return effort
    }

    mutating func setEffort(_ effort: ReasoningEffort?, for model: String) {
        var settings = modelEfforts ?? [:]
        settings[model] = effort?.rawValue
        modelEfforts = settings.isEmpty ? nil : settings
    }
}
