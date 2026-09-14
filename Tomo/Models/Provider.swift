import Foundation

struct Provider: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    var baseURL: String
    var isCustom: Bool
    var models: [String]
    var selectedModel: String?
    var modelEfforts: [String: String]? = nil

    init(id: UUID = UUID(), name: String, baseURL: String, isCustom: Bool = false, models: [String] = [], selectedModel: String? = nil) {
        self.id = id
        self.name = isCustom ? Self.sanitizeName(name) : name
        self.baseURL = baseURL
        self.isCustom = isCustom
        self.models = models
        self.selectedModel = selectedModel
    }

    private static func sanitizeName(_ name: String) -> String {
        return name.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "[^a-zA-Z0-9 ._-]", with: "", options: .regularExpression)
    }
}

extension Provider {
    static let preConfiguredProviders: [Provider] = [
        Provider(
            name: "OpenAI",
            baseURL: "https://api.openai.com/v1",
            models: [
                "gpt-4o",
                "gpt-4o-mini",
                "gpt-4.1",
                "o4-mini",
            ],
            selectedModel: "gpt-4o-mini"
        ),
        Provider(
            name: "Anthropic",
            baseURL: "https://api.anthropic.com/v1",
            models: [
                "claude-haiku-4-5",
                "claude-sonnet-4-6",
                "claude-opus-4-8",
            ],
            selectedModel: "claude-haiku-4-5"
        ),
        Provider(
            name: "Google Gemini",
            baseURL: "https://generativelanguage.googleapis.com/v1beta/openai/",
            models: [
                "gemini-3.5-flash",
                "gemini-3.1-flash-lite",
                "gemini-3.1-pro-preview",
            ],
            selectedModel: "gemini-3.5-flash"
        ),
        Provider(
            name: "OpenRouter",
            baseURL: "https://openrouter.ai/api/v1/",
            models: [
                "google/gemma-3-27b-it:free",
                "qwen/qwen3-32b:free",
            ],
            selectedModel: "google/gemma-3-27b-it:free"
        ),
        Provider(
            name: "Ollama",
            baseURL: "http://localhost:11434/v1",
            models: [
                "gemma3",
                "llama3.2",
            ],
            selectedModel: "gemma3"
        ),
    ]
}
