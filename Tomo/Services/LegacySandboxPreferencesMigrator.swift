import Foundation

enum LegacySandboxPreferencesMigrator {
    static let migrationKey = "tomo.legacySandboxPreferencesMigrated"

    @discardableResult
    static func migrateIfNeeded(
        defaults: UserDefaults = .standard,
        bundleIdentifier: String? = Bundle.main.bundleIdentifier,
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> Bool {
        guard !defaults.bool(forKey: migrationKey),
              let bundleIdentifier, !bundleIdentifier.isEmpty
        else {
            return false
        }

        let preferencesURL = homeDirectory
            .appendingPathComponent("Library/Containers", isDirectory: true)
            .appendingPathComponent(bundleIdentifier, isDirectory: true)
            .appendingPathComponent("Data/Library/Preferences", isDirectory: true)
            .appendingPathComponent("\(bundleIdentifier).plist")

        guard let data = try? Data(contentsOf: preferencesURL),
              let legacy = try? PropertyListSerialization.propertyList(
                from: data,
                options: [],
                format: nil
              ) as? [String: Any]
        else {
            return false
        }

        var migrated = false
        var migratedProviders = false
        var migratedPersonas = false

        for (key, value) in legacy where shouldMigrate(key) {
            let current = defaults.object(forKey: key)
            let shouldReplace = current == nil || shouldReplaceEmptyCollection(
                key: key,
                current: current,
                legacy: value
            )
            guard shouldReplace else { continue }
            defaults.set(value, forKey: key)
            migrated = true
            migratedProviders = migratedProviders || key == "tomo.providers"
            migratedPersonas = migratedPersonas || key == AppConfig.personasKey
        }

        if migratedProviders,
           let selectedProvider = legacy["tomo.selectedProvider"] {
            defaults.set(selectedProvider, forKey: "tomo.selectedProvider")
        }
        if migratedPersonas,
           let selectedPersona = legacy[AppConfig.selectedPersonaKey] {
            defaults.set(selectedPersona, forKey: AppConfig.selectedPersonaKey)
        }

        defaults.set(true, forKey: migrationKey)
        return migrated
    }

    private static func shouldMigrate(_ key: String) -> Bool {
        key.hasPrefix("tomo.") ||
            key.hasPrefix("KeyboardShortcuts_") ||
            key.hasPrefix("SU") ||
            [
                "alwaysOnTop",
                "enableWindowHover",
                "enableWindowHoverKey",
                "hideInputButtons",
                "hideToolbar",
                "hideWindowToolbar",
                "showStandardWindowButtons",
                "showToolbar",
            ].contains(key)
    }

    private static func shouldReplaceEmptyCollection(
        key: String,
        current: Any?,
        legacy: Any
    ) -> Bool {
        guard key == "tomo.providers" || key == AppConfig.personasKey,
              let currentData = current as? Data,
              let legacyData = legacy as? Data
        else {
            return false
        }
        return collectionCount(in: currentData) == 0 && collectionCount(in: legacyData) > 0
    }

    private static func collectionCount(in data: Data) -> Int {
        guard let value = try? JSONSerialization.jsonObject(with: data) else { return -1 }
        if let array = value as? [Any] { return array.count }
        if let dictionary = value as? [String: Any] { return dictionary.count }
        return -1
    }
}
