import AppKit

@MainActor
enum AppWindowCommands {
    @discardableResult
    static func openSettings(tab: String? = nil) -> Bool {
        if let tab {
            AppState.shared.openSettingsTab(tab)
        }
        return performApplicationMenuItem {
            $0.keyEquivalent == "," && $0.keyEquivalentModifierMask.contains(.command)
        }
    }

    @discardableResult
    static func openAbout() -> Bool {
        performApplicationMenuItem { $0.title == "About Tomo" }
    }

    private static func performApplicationMenuItem(
        matching predicate: (NSMenuItem) -> Bool
    ) -> Bool {
        NSApp.activate(ignoringOtherApps: true)
        guard let applicationMenu = NSApp.mainMenu?.items.first?.submenu,
              let index = applicationMenu.items.firstIndex(where: predicate),
              applicationMenu.items[index].isEnabled
        else {
            return false
        }
        applicationMenu.performActionForItem(at: index)
        return true
    }
}
