import Foundation
import Testing
@testable import Tomo

@MainActor
struct UpdateChannelSettingsTests {
    @Test func stableInstallsDefaultToStableWithoutRecordingAnOptOut() throws {
        try withDefaults { defaults in
            let settings = UpdateChannelSettings(defaults: defaults, releaseChannel: "stable")
            #expect(settings.allowedUpdateChannels.isEmpty)
            #expect(defaults.object(forKey: UpdateChannelSettings.preferenceKey) == nil)
        }
    }

    @Test func betaInstallationEnrollsAndStableUpgradePreservesTheChoice() throws {
        try withDefaults { defaults in
            let beta = UpdateChannelSettings(defaults: defaults, releaseChannel: "beta")
            #expect(beta.allowedUpdateChannels == ["beta"])
            let stable = UpdateChannelSettings(defaults: defaults, releaseChannel: "stable")
            #expect(stable.allowedUpdateChannels == ["beta"])
            stable.includeBetaUpdates = false
            let anotherBeta = UpdateChannelSettings(defaults: defaults, releaseChannel: "beta")
            #expect(anotherBeta.allowedUpdateChannels.isEmpty)
        }
    }

    @Test func stableUsersCanExplicitlyOptInAndOut() throws {
        try withDefaults { defaults in
            let settings = UpdateChannelSettings(defaults: defaults, releaseChannel: "stable")
            settings.includeBetaUpdates = true
            #expect(UpdateChannelSettings(defaults: defaults, releaseChannel: "stable").includeBetaUpdates)
            settings.includeBetaUpdates = false
            #expect(!UpdateChannelSettings(defaults: defaults, releaseChannel: "stable").includeBetaUpdates)
        }
    }

    private func withDefaults(_ operation: (UserDefaults) throws -> Void) throws {
        let suite = "TomoUpdateChannels." + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        try operation(defaults)
    }
}
