import Foundation

enum AppConfig {
    static let defaultBundleIdentifier = "llc.wvlen.Tomo"
    static var loggingSubsystem: String {
        Bundle.main.bundleIdentifier ?? defaultBundleIdentifier
    }

    static let apiKeyIdentifier = "tomo.apikey"
    // Base URL config
    static let baseURLKey = "tomo.baseurl" // UserDefaults key
    static let defaultBaseURL = "https://api.openai.com/v1"
    // Model config
    static let modelKey = "tomo.model" // UserDefaults key
    static let defaultModel = "gpt-4o-mini"
    // System prompt config (legacy - for migration)
    static let systemPromptKey = "tomo.systemprompt" // UserDefaults key
    // Persona config
    static let personasKey = "tomo.personas" // UserDefaults key
    static let selectedPersonaKey = "tomo.selectedPersona" // UserDefaults key
    // UI settings
    static let hideTrafficLightButtonsKey = "tomo.showTrafficLightButtons" // UserDefaults key
    static let enableWindowHoverKey = "tomo.enableWindowHover" // UserDefaults key
    static let hideMenuBarIconKey = "tomo.hideMenuBarIcon" // UserDefaults key
    static let hideDockIconKey = "tomo.hideDockIcon" // UserDefaults key
    static let launchAtLoginKey = "tomo.launchAtLogin" // UserDefaults key
    static let disableFrostedGlassKey = "tomo.disableFrostedGlass" // UserDefaults key
    static let followBetweenSpacesKey = "tomo.followBetweenSpaces" // UserDefaults key
    static let highlightThemeKey = "tomo.highlightTheme" // UserDefaults key
    static let defaultHighlightTheme = "atom-one"
    // Settings tab persistence
    static let lastSelectedSettingsTabKey = "tomo.lastSelectedSettingsTab" // UserDefaults key
    // Local OpenAI-compatible API server
    static let localAPIEnabledKey = "tomo.localAPI.enabled"
    static let localAPIPortKey = "tomo.localAPI.port"
    static let defaultLocalAPIPort = 8787

    // Helper property for frosted glass setting
    static var isFrostedGlassDisabled: Bool {
        UserDefaults.standard.bool(forKey: disableFrostedGlassKey)
    }
}
