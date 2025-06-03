import AppKit

extension NSWorkspace {
    /// Get app icon from application name
    func appIcon(for applicationName: String) -> NSImage? {
        // Try to get icon using full path for application
        if let path = fullPath(forApplication: applicationName) {
            return icon(forFile: path)
        }

        // Fallback: try common variations of the app name
        let variations = [
            applicationName,
            "\(applicationName).app",
            applicationName.replacingOccurrences(of: " ", with: "")
        ]

        for variation in variations {
            if let path = fullPath(forApplication: variation) {
                return icon(forFile: path)
            }
        }

        return nil
    }

    /// Get app icon from bundle identifier
    func appIcon(forBundleIdentifier bundleID: String) -> NSImage? {
        guard let path = absolutePathForApplication(withBundleIdentifier: bundleID) else {
            return nil
        }
        return icon(forFile: path)
    }
}
