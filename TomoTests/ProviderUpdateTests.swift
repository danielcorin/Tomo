import Foundation
import Testing
@testable import Tomo

@MainActor
struct ProviderUpdateTests {
    @Test(arguments: ["key", "name", "models"])
    func cliUpdatesPreserveRetainedModelEffortsAcrossReloads(change: String) throws {
        let suite = "TomoProviderUpdateTests." + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var provider = Provider(name: "Fixture", baseURL: "https://fixture.invalid/v1",
            models: ["model-a", "model-b"], selectedModel: "model-a")
        provider.modelEfforts = ["model-a": "xhigh", "model-b": "future-effort"]
        defaults.set(try JSONEncoder().encode([provider]), forKey: "tomo.providers")
        defaults.set(provider.id.uuidString, forKey: "tomo.selectedProvider")
        var keyWrites: [(UUID, String)] = []
        var reloads = 0
        let manager = ProviderConfigurationManager(userDefaults: defaults,
            saveAPIKey: { keyWrites.append(($0, $1)) }, configurationDidChange: { reloads += 1 })
        var input = TomoProviderInput(identifier: provider.id.uuidString)
        switch change {
        case "key": input.apiKey = "fixture-replacement-key"
        case "name": input.name = "Renamed"
        default:
            input.models = ["model-b", "model-c"]
            input.selectedModel = "model-b"
        }
        let updated = try manager.cliUpdateProvider(input)
        manager.loadProviders()
        #expect(manager.providers == [updated])
        #expect(manager.selectedProviderId == provider.id)
        #expect(updated.id == provider.id)
        #expect(updated.modelEfforts?["model-b"] == "future-effort")
        #expect(updated.modelEfforts?["model-a"] == (change == "models" ? nil : "xhigh"))
        #expect(updated.modelEfforts?["model-c"] == nil)
        #expect(updated.name == (change == "name" ? "Renamed" : "Fixture"))
        #expect(reloads == 1)
        #expect(keyWrites.count == (change == "key" ? 1 : 0))
        if change == "key" {
            #expect(keyWrites.first?.0 == provider.id)
            #expect(keyWrites.first?.1 == "fixture-replacement-key")
        }
        let persisted = try #require(defaults.data(forKey: "tomo.providers"))
        #expect(!String(decoding: persisted, as: UTF8.self).contains("fixture-replacement-key"))
    }

    @Test func rejectedKeyUpdateKeepsProviderPreferencesUnchanged() throws {
        let suite = "TomoProviderUpdateTests." + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var provider = Provider(name: "Fixture", baseURL: "https://fixture.invalid/v1",
            models: ["model-a"], selectedModel: "model-a")
        provider.modelEfforts = ["model-a": "xhigh"]
        let original = try JSONEncoder().encode([provider])
        defaults.set(original, forKey: "tomo.providers")
        var reloads = 0
        let manager = ProviderConfigurationManager(userDefaults: defaults,
            saveAPIKey: { _, _ in throw KeychainError.itemNotFound },
            configurationDidChange: { reloads += 1 })
        #expect(throws: KeychainError.self) {
            try manager.cliUpdateProvider(.init(identifier: provider.id.uuidString,
                name: "Changed", apiKey: "fixture-replacement-key"))
        }
        #expect(manager.providers == [provider])
        #expect(defaults.data(forKey: "tomo.providers") == original)
        #expect(reloads == 0)
    }
}
