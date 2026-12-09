import AppKit
import Sparkle
import SwiftUI

extension NSWindow {
    func containsHostingView<Content: View>(ofType _: Content.Type) -> Bool {
        guard let rootView = contentViewController?.view else { return false }
        return rootView.containsSubview(ofType: NSHostingView<Content>.self)
    }
}

extension NSView {
    func containsSubview<T: NSView>(ofType type: T.Type) -> Bool {
        if self is T { return true }
        return subviews.contains { $0.containsSubview(ofType: type) }
    }
}

class AppDelegate: NSObject, NSApplicationDelegate {
    weak var appState: AppState?
    private var statusBarItem: NSStatusItem?
    var updaterController: SPUStandardUpdaterController?

    func applicationDidFinishLaunching(_: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
        _ = OpenAIService.shared()
        setupMenuBar()
        setupNotificationObservers()
        applyDockIconSetting()
        LaunchAtLoginManager.shared.syncWithSystem()
        Task { @MainActor in
            LocalAPIServerManager.shared.startIfEnabled()
            TomoCLIRuntime.shared.start()
        }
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

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleOpenSettings(_:)),
            name: .openSettings,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleOpenAbout),
            name: .openAbout,
            object: nil
        )
    }

    @MainActor @objc private func handleOpenSettings(_ notification: Notification) {
        AppWindowCommands.openSettings(tab: notification.userInfo?["tab"] as? String)
    }

    @MainActor @objc private func handleOpenAbout() {
        AppWindowCommands.openAbout()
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
        let wasSettingsOpen = NSApp.windows.contains { window in
            window.containsHostingView(ofType: SettingsView.self)
        }

        let wasMainWindowVisible = NSApp.windows.contains { window in
            window.containsHostingView(ofType: ContentView.self) && window.isVisible
        }

        applyDockIconSetting()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            if wasSettingsOpen {
                AppWindowCommands.openSettings()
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

        menu.addItem(NSMenuItem(title: "About Tomo", action: #selector(openAbout), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Install Tomo CLI\u{2026}", action: #selector(installCLI), keyEquivalent: ""))
        menu.addItem(NSMenuItem.separator())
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

    @objc private func openAbout() {
        NSApp.activate(ignoringOtherApps: true)
        NotificationCenter.default.post(name: .openAbout, object: nil)
    }

    @MainActor @objc private func installCLI() {
        CLIInstaller.installAndPresentResult()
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

    func applicationWillTerminate(_: Notification) {
        // A reply still streaming is kept as truncated text.
        AppState.shared.chatAppState.chatViewModel.saveHistoryNow()
        TomoCLIRuntime.shared.stop()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }
}
