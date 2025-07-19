import Foundation
import SwiftUI
import AppKit
import OSLog

@MainActor
class WindowManager: NSObject, ObservableObject, NSWindowDelegate {
    private var mainWindow: NSWindow?
    private let windowPositioningService = WindowPositioningService()
    private let logger = Logger(subsystem: "com.wvlen.Tomo", category: "WindowManager")

    weak var appState: AppState?

    override init() {
        super.init()
        setupWindowNotifications()
    }

    private func setupWindowNotifications() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(windowDidBecomeMain(_:)),
            name: NSWindow.didBecomeMainNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(windowDidResignMain(_:)),
            name: NSWindow.didResignMainNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(windowWillClose(_:)),
            name: NSWindow.willCloseNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(windowDidMiniaturize(_:)),
            name: NSWindow.didMiniaturizeNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleWindowSettingsChanged(_:)),
            name: NSNotification.Name("WindowSettingsChanged"),
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(applicationDidBecomeActive(_:)),
            name: NSApplication.didBecomeActiveNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(applicationDidResignActive(_:)),
            name: NSApplication.didResignActiveNotification,
            object: nil
        )
    }

        @objc public func windowDidBecomeMain(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }

        mainWindow = window
        window.isMovableByWindowBackground = true

        if window.title == "Tomo" {
            window.delegate = self
            configureTomoWindow(window)
        }

        window.minSize = NSSize(
            width: DesignSystem.Size.minWindowWidth,
            height: DesignSystem.Size.minWindowHeight
        )
    }

    @objc public func windowDidResignMain(_ notification: Notification) {
        guard let window = notification.object as? NSWindow,
              window.title == "Tomo" else { return }

        appState?.hideModelSelector()
    }

    @objc public func windowWillClose(_ notification: Notification) {}

    @objc public func windowDidMiniaturize(_ notification: Notification) {
        guard let window = notification.object as? NSWindow,
              window.title == "Tomo" else { return }

        appState?.hideModelSelector()
    }

    @objc private func handleWindowSettingsChanged(_ notification: Notification) {
        for window in NSApp.windows where window.title == "Tomo" {
            applyTrafficLightButtonSetting(to: window)
            applyWindowHoverSetting(to: window)
            applySpaceFollowingSetting(to: window)
        }
    }

    @objc private func applicationDidBecomeActive(_ notification: Notification) {}

    @objc private func applicationDidResignActive(_ notification: Notification) {}

    private func configureTomoWindow(_ window: NSWindow) {
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = true
        window.level = NSWindow.Level.floating
        window.styleMask.insert(.resizable)

        applyTrafficLightButtonSetting(to: window)
        applyWindowHoverSetting(to: window)
        applySpaceFollowingSetting(to: window)
    }

    private func applyTrafficLightButtonSetting(to window: NSWindow) {
        let hideButtons = UserDefaults.standard.object(forKey: AppConfig.hideTrafficLightButtonsKey) as? Bool ?? false
        window.standardWindowButton(.closeButton)?.isHidden = hideButtons
        window.standardWindowButton(.miniaturizeButton)?.isHidden = hideButtons
        window.standardWindowButton(.zoomButton)?.isHidden = hideButtons
    }

    private func applyWindowHoverSetting(to window: NSWindow) {
        let enableHover = UserDefaults.standard.bool(forKey: AppConfig.enableWindowHoverKey)
        window.level = enableHover ? NSWindow.Level.floating : NSWindow.Level.normal
    }
    
    private func applySpaceFollowingSetting(to window: NSWindow) {
        let followBetweenSpaces = UserDefaults.standard.bool(forKey: AppConfig.followBetweenSpacesKey)
        if followBetweenSpaces {
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        } else {
            window.collectionBehavior = []
        }
    }

    func getTomoWindow() -> NSWindow? {
        if let mainWindow = self.mainWindow, mainWindow.title == "Tomo" {
            return mainWindow
        }
        return NSApp.windows.first { $0.title == "Tomo" }
    }

    func showAndFocusTomoWindow() {
        NSApp.activate(ignoringOtherApps: true)
        NSRunningApplication.current.activate(options: [.activateAllWindows])

        if let specificWindow = getTomoWindow() {
            specificWindow.makeKeyAndOrderFront(nil)
            specificWindow.orderFrontRegardless()

            if specificWindow.isMiniaturized {
                specificWindow.deminiaturize(nil)
            }
        }

        NotificationCenter.default.post(name: NSNotification.Name("FocusTextInput"), object: nil)
    }

    func toggleVisibility() {
        if NSApp.isActive {
            let tomoWindow = getTomoWindow()

            if let currentTomoWindow = tomoWindow, currentTomoWindow.isVisible {
                NSApp.hide(nil)
                appState?.hideModelSelector()
            } else {
                showAndFocusTomoWindow()
            }
        } else {
            showAndFocusTomoWindow()
        }
    }

    func makeVisible() {
        let window = mainWindow ?? NSApp.windows.first
        let windowIsActuallyVisible = window?.isVisible ?? false

        if !windowIsActuallyVisible {
            NSApp.activate(ignoringOtherApps: true)
            window?.makeKeyAndOrderFront(nil)

            if let window = window {
                window.orderFrontRegardless()
                NSRunningApplication.current.activate(options: [.activateAllWindows])
            }
        } else {
            NSApp.activate(ignoringOtherApps: true)
            if let window = mainWindow ?? NSApp.windows.first {
                window.makeKeyAndOrderFront(nil)
                window.orderFrontRegardless()
                NSRunningApplication.current.activate(options: [.activateAllWindows])
            }
        }
    }

    func moveWindowToPosition(_ position: WindowPositioningService.WindowPosition) {
        guard let window = getTomoWindow() else { return }
        windowPositioningService.moveWindow(to: position, window: window)
    }

    // MARK: - NSWindowDelegate

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if sender.title == "Tomo" {
            NSApp.hide(nil)
            appState?.hideModelSelector()
            return false
        }
        return true
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }
}
