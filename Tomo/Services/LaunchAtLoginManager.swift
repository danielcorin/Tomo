import Foundation
import ServiceManagement

class LaunchAtLoginManager {
    static let shared = LaunchAtLoginManager()

    private init() {}

    var isEnabled: Bool {
        get {
            UserDefaults.standard.bool(forKey: AppConfig.launchAtLoginKey)
        }
        set {
            UserDefaults.standard.set(newValue, forKey: AppConfig.launchAtLoginKey)
            updateLoginItem(enabled: newValue)
        }
    }

    private func updateLoginItem(enabled: Bool) {
        guard let bundleIdentifier = Bundle.main.bundleIdentifier else {
            print("Failed to get bundle identifier")
            return
        }

        if #available(macOS 13.0, *) {
            do {
                if enabled {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
            } catch {
                print("Failed to \(enabled ? "register" : "unregister") login item: \(error)")
            }
        } else {
            // Fallback for older macOS versions
            let success = SMLoginItemSetEnabled(bundleIdentifier as CFString, enabled)
            if !success {
                print("Failed to \(enabled ? "enable" : "disable") login item")
            }
        }
    }

    func syncWithSystem() {
        let currentSetting = UserDefaults.standard.bool(forKey: AppConfig.launchAtLoginKey)
        updateLoginItem(enabled: currentSetting)
    }
}
