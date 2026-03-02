import AppKit
import Sparkle
import SwiftUI

class AppDelegate: NSObject, NSApplicationDelegate {
    weak var appState: AppState?
    private var statusBarItem: NSStatusItem?
    weak var updaterController: SPUStandardUpdaterController?

    func applicationDidFinishLaunching(_: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
        _ = OpenAIService.shared()
        setupMenuBar()
        setupNotificationObservers()
        applyDockIconSetting()
        LaunchAtLoginManager.shared.syncWithSystem()
    }

    private func setupNotificationObservers() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleMenuBarSettingsChanged),
            name: .menuBarSettingsChanged,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleDockSettingsChanged),
            name: .dockSettingsChanged,
            object: nil
        )
    }

    @objc private func handleMenuBarSettingsChanged() {
        let hideMenuBar = UserDefaults.standard.bool(forKey: AppConfig.hideMenuBarIconKey)

        if hideMenuBar {
            statusBarItem = nil
        } else {
            setupMenuBar()
        }
    }

    @objc private func handleDockSettingsChanged() {
        let settingsWindow = NSApp.windows.first { window in
            window.title == "Settings" ||
                window.contentViewController?.view.subviews.contains { $0 is NSHostingView<SettingsView> } == true
        }
        let wasSettingsOpen = settingsWindow != nil

        let mainWindow = NSApp.windows.first { $0.title == "Tomo" }
        let wasMainWindowVisible = mainWindow?.isVisible == true

        applyDockIconSetting()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            if wasSettingsOpen {
                NotificationCenter.default.post(name: .openSettings, object: nil)
            }

            if wasMainWindowVisible {
                Task { @MainActor in
                    self.appState?.makeVisible()
                }
            }
        }
    }

    private func applyDockIconSetting() {
        let hideDockIcon = UserDefaults.standard.bool(forKey: AppConfig.hideDockIconKey)

        if hideDockIcon {
            NSApp.setActivationPolicy(.accessory)
        } else {
            NSApp.setActivationPolicy(.regular)
        }
    }

    private func setupMenuBar() {
        let hideMenuBar = UserDefaults.standard.bool(forKey: AppConfig.hideMenuBarIconKey)

        guard !hideMenuBar else { return }

        statusBarItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

        if let statusButton = statusBarItem?.button {
            statusButton.image = NSImage(named: "MenuBarIcon")
            statusButton.image?.isTemplate = true
        }

        let menu = NSMenu()

        menu.addItem(NSMenuItem(title: "Open Tomo", action: #selector(showWindow), keyEquivalent: ""))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Check for Updates...", action: #selector(checkForUpdates), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Preferences...", action: #selector(openPreferences), keyEquivalent: ","))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(quitApp), keyEquivalent: "q"))

        statusBarItem?.menu = menu
    }

    @objc private func showWindow() {
        Task { @MainActor in
            appState?.makeVisible()
        }
    }

    @objc private func checkForUpdates() {
        updaterController?.updater.checkForUpdates()
    }

    @objc private func openPreferences() {
        NotificationCenter.default.post(name: .openSettings, object: nil)
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }

    func applicationShouldHandleReopen(_: NSApplication, hasVisibleWindows _: Bool) -> Bool {
        Task { @MainActor in
            appState?.makeVisible()
        }
        return true
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }
}
