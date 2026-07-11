import Foundation
import ServiceManagement

class LaunchAtLoginManager {
    static let shared = LaunchAtLoginManager()

    private init() {}

    var isEnabled: Bool {
        get {
            if #available(macOS 13.0, *) {
                return SMAppService.mainApp.status == .enabled
            }
            return UserDefaults.standard.bool(forKey: AppConfig.launchAtLoginKey)
        }
        set {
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
                UserDefaults.standard.set(enabled, forKey: AppConfig.launchAtLoginKey)
            } catch {
                print("Failed to \(enabled ? "register" : "unregister") login item: \(error)")
            }
        } else {
            let success = SMLoginItemSetEnabled(bundleIdentifier as CFString, enabled)
            if success {
                UserDefaults.standard.set(enabled, forKey: AppConfig.launchAtLoginKey)
            } else {
                print("Failed to \(enabled ? "enable" : "disable") login item")
            }
        }
    }

    func syncWithSystem() {
        let currentSetting = UserDefaults.standard.bool(forKey: AppConfig.launchAtLoginKey)
        guard currentSetting != isEnabled else { return }
        updateLoginItem(enabled: currentSetting)
    }
}
