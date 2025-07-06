import Foundation
import KeyboardShortcuts
import OSLog

@MainActor
class KeyboardShortcutsManager: ObservableObject {
    private let logger = Logger(subsystem: "com.wvlen.Tomo", category: "KeyboardShortcutsManager")

    weak var appState: AppState?
    weak var windowManager: WindowManager?

    init() {
        setupDefaultShortcuts()
        registerShortcutActions()
    }

    private func setupDefaultShortcuts() {
        // Set default shortcut if not already set
        if KeyboardShortcuts.getShortcut(for: .toggleApp) == nil {
            KeyboardShortcuts.setShortcut(.init(.space, modifiers: [.control, .option]), for: .toggleApp)
        }

        if KeyboardShortcuts.getShortcut(for: .captureSelectedText) == nil {
            KeyboardShortcuts.setShortcut(.init(.c, modifiers: [.control, .option]), for: .captureSelectedText)
        }

        if KeyboardShortcuts.getShortcut(for: .captureWindow) == nil {
            KeyboardShortcuts.setShortcut(.init(.w, modifiers: [.control, .option]), for: .captureWindow)
        }

        if KeyboardShortcuts.getShortcut(for: .captureInteractive) == nil {
            KeyboardShortcuts.setShortcut(.init(.s, modifiers: [.control, .option]), for: .captureInteractive)
        }

        if KeyboardShortcuts.getShortcut(for: .captureFullScreen) == nil {
            KeyboardShortcuts.setShortcut(.init(.f, modifiers: [.control, .option]), for: .captureFullScreen)
        }

        if KeyboardShortcuts.getShortcut(for: .moveWindowLeft) == nil {
            KeyboardShortcuts.setShortcut(.init(.leftArrow, modifiers: [.control, .command]), for: .moveWindowLeft)
        }

        if KeyboardShortcuts.getShortcut(for: .moveWindowRight) == nil {
            KeyboardShortcuts.setShortcut(.init(.rightArrow, modifiers: [.control, .command]), for: .moveWindowRight)
        }

        if KeyboardShortcuts.getShortcut(for: .moveWindowTop) == nil {
            KeyboardShortcuts.setShortcut(.init(.upArrow, modifiers: [.control, .command]), for: .moveWindowTop)
        }

        if KeyboardShortcuts.getShortcut(for: .moveWindowBottom) == nil {
            KeyboardShortcuts.setShortcut(.init(.downArrow, modifiers: [.control, .command]), for: .moveWindowBottom)
        }
    }

    private func registerShortcutActions() {
        KeyboardShortcuts.onKeyUp(for: .toggleApp) { [weak self] in
            self?.handleToggleApp()
        }

        KeyboardShortcuts.onKeyUp(for: .captureSelectedText) { [weak self] in
            self?.handleCaptureSelectedText()
        }

        KeyboardShortcuts.onKeyUp(for: .captureWindow) { [weak self] in
            self?.handleCaptureWindow()
        }

        KeyboardShortcuts.onKeyUp(for: .captureInteractive) { [weak self] in
            self?.handleCaptureInteractive()
        }

        KeyboardShortcuts.onKeyUp(for: .captureFullScreen) { [weak self] in
            self?.handleCaptureFullScreen()
        }

        KeyboardShortcuts.onKeyUp(for: .moveWindowLeft) { [weak self] in
            self?.handleMoveWindow(.left)
        }

        KeyboardShortcuts.onKeyUp(for: .moveWindowRight) { [weak self] in
            self?.handleMoveWindow(.right)
        }

        KeyboardShortcuts.onKeyUp(for: .moveWindowTop) { [weak self] in
            self?.handleMoveWindow(.top)
        }

        KeyboardShortcuts.onKeyUp(for: .moveWindowBottom) { [weak self] in
            self?.handleMoveWindow(.bottom)
        }
    }

    // MARK: - Action Handlers

    private func handleToggleApp() {
        windowManager?.toggleVisibility()
    }

    private func handleCaptureSelectedText() {
        appState?.chatAppState.captureSelectedText()
    }

    private func handleCaptureWindow() {
        NotificationCenter.default.post(name: NSNotification.Name("CaptureWindow"), object: nil)
    }

    private func handleCaptureInteractive() {
        NotificationCenter.default.post(name: NSNotification.Name("CaptureInteractive"), object: nil)
    }

    private func handleCaptureFullScreen() {
        NotificationCenter.default.post(name: NSNotification.Name("CaptureFullScreen"), object: nil)
    }

    private func handleMoveWindow(_ position: WindowPositioningService.WindowPosition) {
        windowManager?.moveWindowToPosition(position)
    }
}
