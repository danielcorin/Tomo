import Foundation

struct AppConfig {
    static let apiKeyIdentifier = "tomo.apikey"
    // Base URL config
    static let baseURLKey = "tomo.baseurl"  // UserDefaults key
    static let defaultBaseURL = "https://api.openai.com/v1"
    // Model config
    static let modelKey = "tomo.model"  // UserDefaults key
    static let defaultModel = "gpt-4o-mini"
    // System prompt config
    static let systemPromptKey = "tomo.systemprompt"  // UserDefaults key
    // UI settings
    static let hideTrafficLightButtonsKey = "tomo.showTrafficLightButtons" // UserDefaults key
    static let enableWindowHoverKey = "tomo.enableWindowHover" // UserDefaults key
    static let hideMenuBarIconKey = "tomo.hideMenuBarIcon" // UserDefaults key
    static let hideDockIconKey = "tomo.hideDockIcon" // UserDefaults key
    static let launchAtLoginKey = "tomo.launchAtLogin" // UserDefaults key
    // Settings tab persistence
    static let lastSelectedSettingsTabKey = "tomo.lastSelectedSettingsTab" // UserDefaults key
}
