import Foundation

enum ProviderURLs {
    static let modelListUrls = [
        "https://api.openai.com/v1": "https://platform.openai.com/docs/models",
        "https://api.anthropic.com/v1": "https://docs.anthropic.com/en/docs/about-claude/models/all-models",
        "https://openrouter.ai/api/v1/": "https://openrouter.ai/models",
        "https://generativelanguage.googleapis.com/v1beta/openai/": "https://ai.google.dev/gemini-api/docs/models",
    ]

    static let apiKeyUrls = [
        "https://api.openai.com/v1": "https://platform.openai.com/api-keys",
        "https://api.anthropic.com/v1": "https://platform.claude.com/settings/keys",
        "https://openrouter.ai/api/v1/": "https://openrouter.ai/workspaces/default/keys",
        "https://generativelanguage.googleapis.com/v1beta/openai/": "https://ai.google.dev/gemini-api/docs/api-key",
    ]
}
