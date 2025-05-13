import Foundation

struct APIConfig {
    static let apiKeyIdentifier = "openai.apikey"
    // Base URL config
    static let baseURLKey = "openai.baseurl"  // UserDefaults key
    static let defaultBaseURL = "https://api.openai.com/v1"
    // Model config
    static let modelKey = "openai.model"  // UserDefaults key
    static let defaultModel = "gpt-4o"
    // System prompt config
    static let systemPromptKey = "openai.systemprompt"  // UserDefaults key
}
