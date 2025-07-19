import Foundation

struct Provider: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    var baseURL: String
    var isCustom: Bool
    var models: [String]
    var selectedModel: String?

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
                "claude-3-5-haiku-latest",
                "claude-3-7-sonnet-latest",
                "claude-4-sonnet-20250514",
                "claude-4-opus-20250514",
            ],
            selectedModel: "claude-3-5-haiku-latest"
        ),
        Provider(
            name: "Google Gemini",
            baseURL: "https://generativelanguage.googleapis.com/v1beta/",
            models: [
                "gemini-2.0-flash",
                "gemini-2.5-flash-preview-05-20",
                "gemini-2.5-pro-preview-06-05",
            ],
            selectedModel: "gemini-2.0-flash"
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
