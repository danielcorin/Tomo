import AppKit
import os

private final class AppIconCache {
    static let shared = AppIconCache()

    private let lock = OSAllocatedUnfairLock()
    private var storage: [String: NSImage?] = [:]

    func value(for key: String) -> NSImage?? {
        lock.withLock { storage[key] }
    }

    func setValue(_ value: NSImage?, for key: String) {
        lock.withLock { storage[key] = value }
    }
}

extension NSWorkspace {
    /// Get app icon from application name
    func appIcon(for applicationName: String) -> NSImage? {
        if let cached = AppIconCache.shared.value(for: applicationName) {
            return cached
        }

        let icon = resolveAppIcon(for: applicationName)
        AppIconCache.shared.setValue(icon, for: applicationName)
        return icon
    }

    private func resolveAppIcon(for applicationName: String) -> NSImage? {
        // First try to find the app by searching for it
        let variations = [
            applicationName,
            "\(applicationName).app",
            applicationName.replacingOccurrences(of: " ", with: ""),
        ]

        for variation in variations {
            // Try to find app in Applications folder
            let applicationsURL = URL(fileURLWithPath: "/Applications")
            let appURL = applicationsURL.appendingPathComponent(variation.hasSuffix(".app") ? variation : "\(variation).app")

            if FileManager.default.fileExists(atPath: appURL.path) {
                return icon(forFile: appURL.path)
            }

            // Try to find in user Applications folder
            if let userAppsURL = FileManager.default.urls(for: .applicationDirectory, in: .userDomainMask).first {
                let userAppURL = userAppsURL.appendingPathComponent(variation.hasSuffix(".app") ? variation : "\(variation).app")
                if FileManager.default.fileExists(atPath: userAppURL.path) {
                    return icon(forFile: userAppURL.path)
                }
            }
        }

        // Fallback: try to find by bundle identifier if the name looks like one
        if applicationName.contains(".") {
            return appIcon(forBundleIdentifier: applicationName)
        }

        return nil
    }

    /// Get app icon from bundle identifier
    func appIcon(forBundleIdentifier bundleID: String) -> NSImage? {
        let urls = urlsForApplications(withBundleIdentifier: bundleID)
        guard let url = urls.first else {
            return nil
        }
        return icon(forFile: url.path)
    }
}
