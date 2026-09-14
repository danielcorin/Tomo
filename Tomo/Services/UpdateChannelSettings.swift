import Foundation
import Sparkle

@MainActor
final class UpdateChannelSettings: NSObject, ObservableObject, @preconcurrency SPUUpdaterDelegate {
    static let shared = UpdateChannelSettings()
    static let preferenceKey = "tomo.updates.includeBetas"
    private let defaults: UserDefaults

    @Published var includeBetaUpdates: Bool {
        didSet { defaults.set(includeBetaUpdates, forKey: Self.preferenceKey) }
    }

    init(defaults: UserDefaults = .standard,
         releaseChannel: String = Bundle.main.object(forInfoDictionaryKey: "TomoReleaseChannel") as? String ?? "stable") {
        self.defaults = defaults
        let savedPreference = defaults.object(forKey: Self.preferenceKey) as? Bool
        includeBetaUpdates = savedPreference ?? (releaseChannel == "beta")
        super.init()
        // Installing a beta enrolls in subsequent betas, including after a stable update.
        // Preserve explicit opt-outs, and leave untouched stable installs opted out.
        if savedPreference == nil && includeBetaUpdates {
            defaults.set(true, forKey: Self.preferenceKey)
        }
    }

    var allowedUpdateChannels: Set<String> { includeBetaUpdates ? ["beta"] : [] }

    func allowedChannels(for updater: SPUUpdater) -> Set<String> {
        allowedUpdateChannels // Sparkle always includes the default (stable) channel.
    }
}
