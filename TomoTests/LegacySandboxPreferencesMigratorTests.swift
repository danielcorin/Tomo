import Foundation
import Testing

@testable import Tomo

struct LegacySandboxPreferencesMigratorTests {
    @Test func migratesLegacyCollectionsAndPreservesNewPreferences() throws {
        let suiteName = "TomoMigrationTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("TomoMigrationTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let bundleIdentifier = "llc.wvlen.Tomo.MigrationTests"
        let preferencesURL = root
            .appendingPathComponent("Library/Containers", isDirectory: true)
            .appendingPathComponent(bundleIdentifier, isDirectory: true)
            .appendingPathComponent("Data/Library/Preferences", isDirectory: true)
            .appendingPathComponent("\(bundleIdentifier).plist")
        try FileManager.default.createDirectory(
            at: preferencesURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        let legacyProviders = Data("[{\"name\":\"Legacy\"}]".utf8)
        let legacyPersonas = Data("[{\"name\":\"Reviewer\"}]".utf8)
        let legacy: [String: Any] = [
            "tomo.providers": legacyProviders,
            "tomo.selectedProvider": "legacy-provider-id",
            AppConfig.personasKey: legacyPersonas,
            AppConfig.selectedPersonaKey: "legacy-persona-id",
            AppConfig.highlightThemeKey: "tokyo-night",
            "KeyboardShortcuts_toggleApp": "shortcut",
            "NSWindow Frame settings": "do not migrate",
        ]
        let plist = try PropertyListSerialization.data(
            fromPropertyList: legacy,
            format: .binary,
            options: 0
        )
        try plist.write(to: preferencesURL)

        defaults.set(Data("[]".utf8), forKey: "tomo.providers")
        defaults.set(Data("[]".utf8), forKey: AppConfig.personasKey)
        defaults.set("github", forKey: AppConfig.highlightThemeKey)

        let migrated = LegacySandboxPreferencesMigrator.migrateIfNeeded(
            defaults: defaults,
            bundleIdentifier: bundleIdentifier,
            homeDirectory: root
        )

        #expect(migrated)
        #expect(defaults.data(forKey: "tomo.providers") == legacyProviders)
        #expect(defaults.string(forKey: "tomo.selectedProvider") == "legacy-provider-id")
        #expect(defaults.data(forKey: AppConfig.personasKey) == legacyPersonas)
        #expect(defaults.string(forKey: AppConfig.selectedPersonaKey) == "legacy-persona-id")
        #expect(defaults.string(forKey: AppConfig.highlightThemeKey) == "github")
        #expect(defaults.string(forKey: "KeyboardShortcuts_toggleApp") == "shortcut")
        #expect(defaults.object(forKey: "NSWindow Frame settings") == nil)
        #expect(defaults.bool(forKey: LegacySandboxPreferencesMigrator.migrationKey))

        defaults.set(Data("[{\"name\":\"New\"}]".utf8), forKey: "tomo.providers")
        #expect(!LegacySandboxPreferencesMigrator.migrateIfNeeded(
            defaults: defaults,
            bundleIdentifier: bundleIdentifier,
            homeDirectory: root
        ))
        #expect(defaults.data(forKey: "tomo.providers") != legacyProviders)
    }
}
