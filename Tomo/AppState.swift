//
//  AppState.swift
//  Tomo
//
//  Created by AI on 4/15/25.
//

import Foundation
import SwiftUI
import HotKey
import AppKit
import KeyboardShortcuts
import OSLog
import Combine

@MainActor
class ChatAppState: ObservableObject {
    @Published var chatViewModel = ChatViewModel()
    private let textCaptureService = TextCaptureService()
    private let logger = Logger(subsystem: "com.wvlen.Tomo", category: "ChatAppState")

    // Reference to the parent AppState for makeVisible access
    weak var parentAppState: AppState?

    init() {
        // Observe the ClearChat notification
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleClearChat),
            name: NSNotification.Name("ClearChat"),
            object: nil
        )
    }

    @objc private func handleClearChat() {
        // Make sure we handle the clear chat properly even if we are currently streaming
        if chatViewModel.isProcessing {
            // The streaming should already be stopped by the StopStreaming notification
            // but we'll make sure here too
            chatViewModel.truncateResponse()
        }

        // Now safe to clear all messages
        chatViewModel.clearMessages()
    }

    func captureSelectedText() {
        Task {
            do {
                // Capture the selected text from the current app
                let capturedText = try await textCaptureService.captureSelectedText()

                // Add the text to the chat view model
                await MainActor.run {
                    chatViewModel.addCapturedText(capturedText)
                }

                // Make the app visible to show the captured text
                parentAppState?.makeVisible()

                // Focus the chat input
                NotificationCenter.default.post(name: NSNotification.Name("FocusTextInput"), object: nil)
            } catch {
                logger.error("Error capturing text: \(error.localizedDescription)")

                // Only show the app for errors that might need user attention
                if let captureError = error as? TextCaptureService.TextCaptureError,
                   captureError == .accessibilityPermissionDenied {
                    parentAppState?.makeVisible()

                    // Focus the chat input
                    NotificationCenter.default.post(name: NSNotification.Name("FocusTextInput"), object: nil)
                }
            }
        }
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }
}

// Main AppState class
@MainActor
class AppState: NSObject, ObservableObject, NSWindowDelegate {
    static let shared = AppState()

    @Published var chatAppState = ChatAppState()
    @Published var searchService = SearchService()
    @Published var desiredSettingsTab: String = UserDefaults.standard.string(forKey: AppConfig.lastSelectedSettingsTabKey) ?? "Providers"
    @Published var isModelSelectorVisible = false
    @Published var selectorMode: SelectorMode = .models
    private var lastSelectorActionTime: Date = Date.distantPast
    private var lastSelectorAction: String = ""

    private var mainWindow: NSWindow?
    private let windowPositioningService = WindowPositioningService()
    private var cancellables = Set<AnyCancellable>()

    private override init() {
        super.init()
        chatAppState.parentAppState = self
        setupKeyboardShortcuts()

        // Set up window notification observers
        NotificationCenter.default.addObserver(self, selector: #selector(windowDidBecomeMain(_:)), name: NSWindow.didBecomeMainNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(windowDidResignMain(_:)), name: NSWindow.didResignMainNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(windowWillClose(_:)), name: NSWindow.willCloseNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(windowDidMiniaturize(_:)), name: NSWindow.didMiniaturizeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(handleWindowSettingsChanged(_:)), name: NSNotification.Name("WindowSettingsChanged"), object: nil)

        // Track when application becomes active/inactive to help sync window visibility state
        NotificationCenter.default.addObserver(self, selector: #selector(applicationDidBecomeActive(_:)), name: NSApplication.didBecomeActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(applicationDidResignActive(_:)), name: NSApplication.didResignActiveNotification, object: nil)

        // Observe model selector notifications
        NotificationCenter.default.addObserver(self, selector: #selector(handleShowModelSelector(_:)), name: NSNotification.Name("ShowModelSelector"), object: nil)

        // Observe changes to messages to update search results
        setupMessageObserver()

        // Propagate changes from searchService to ensure UI updates
        searchService.objectWillChange
            .sink { [weak self] _ in
                DispatchQueue.main.async {
                    self?.objectWillChange.send()
                }
            }
            .store(in: &cancellables)
    }

    private func setupKeyboardShortcuts() {
        // Set default shortcut if not already set
        if KeyboardShortcuts.getShortcut(for: .toggleApp) == nil {
            // Control+Option+Space
            KeyboardShortcuts.setShortcut(.init(.space, modifiers: [.control, .option]), for: .toggleApp)
        }

        // Set default text capture shortcut if not already set
        if KeyboardShortcuts.getShortcut(for: .captureSelectedText) == nil {
            // Control+Option+C
            KeyboardShortcuts.setShortcut(.init(.c, modifiers: [.control, .option]), for: .captureSelectedText)
        }

        // Set default window capture shortcut if not already set
        if KeyboardShortcuts.getShortcut(for: .captureWindow) == nil {
            // Command+Shift+W
            KeyboardShortcuts.setShortcut(.init(.w, modifiers: [.control, .option]), for: .captureWindow)
        }

        // Set default interactive screenshot shortcut if not already set
        if KeyboardShortcuts.getShortcut(for: .captureInteractive) == nil {
            // Command+Shift+S
            KeyboardShortcuts.setShortcut(.init(.s, modifiers: [.control, .option]), for: .captureInteractive)
        }

        // Set default full screen capture shortcut if not already set
        if KeyboardShortcuts.getShortcut(for: .captureFullScreen) == nil {
            // Control+Option+F
            KeyboardShortcuts.setShortcut(.init(.f, modifiers: [.control, .option]), for: .captureFullScreen)
        }

        // Set default window positioning shortcuts if not already set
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

        // Register the app toggle action
        KeyboardShortcuts.onKeyUp(for: .toggleApp) { [weak self] in
            self?.toggleVisibility()
        }

        // Register text capture action
        KeyboardShortcuts.onKeyUp(for: .captureSelectedText) { [weak self] in
            // Only post the notification, showing the window is handled after capture
            // similar to the other capture methods
            self?.chatAppState.captureSelectedText()
        }

        // Register window capture action
        KeyboardShortcuts.onKeyUp(for: .captureWindow) {
            // Post the notification for window capture
            NotificationCenter.default.post(name: NSNotification.Name("CaptureWindow"), object: nil)
        }

        // Register interactive screenshot action
        KeyboardShortcuts.onKeyUp(for: .captureInteractive) {
            // Post the notification for interactive capture
            NotificationCenter.default.post(name: NSNotification.Name("CaptureInteractive"), object: nil)
        }

        // Register full screen capture action
        KeyboardShortcuts.onKeyUp(for: .captureFullScreen) {
            // Post the notification for full screen capture
            NotificationCenter.default.post(name: NSNotification.Name("CaptureFullScreen"), object: nil)
        }

        // Register window positioning actions
        KeyboardShortcuts.onKeyUp(for: .moveWindowLeft) { [weak self] in
            self?.moveWindowToPosition(.left)
        }

        KeyboardShortcuts.onKeyUp(for: .moveWindowRight) { [weak self] in
            self?.moveWindowToPosition(.right)
        }

        KeyboardShortcuts.onKeyUp(for: .moveWindowTop) { [weak self] in
            self?.moveWindowToPosition(.top)
        }

        KeyboardShortcuts.onKeyUp(for: .moveWindowBottom) { [weak self] in
            self?.moveWindowToPosition(.bottom)
        }


    }

    @objc public func windowDidBecomeMain(_ notification: Notification) {
        if let window = notification.object as? NSWindow {
            // Store reference to the main window
            mainWindow = window

            // Apply native drag behavior to all windows
            window.isMovableByWindowBackground = true

            if window.title == "Tomo" {
                // Set up window delegate to handle close events
                window.delegate = self

                // Configure window appearance
                window.titlebarAppearsTransparent = true
                window.titleVisibility = .hidden
                window.backgroundColor = .clear
                window.isOpaque = false
                window.hasShadow = true
                window.level = NSWindow.Level.floating
                window.styleMask.insert(.resizable)
                // Apply traffic light settings only for Tomo window
                applyTrafficLightButtonSetting(to: window)
                applyWindowHoverSetting(to: window)
            }

            // Set min size
            window.minSize = NSSize(width: DesignSystem.Size.minWindowWidth, height: DesignSystem.Size.minWindowHeight)
        }
    }

    @objc public func windowDidResignMain(_ notification: Notification) {
        if let window = notification.object as? NSWindow, window.title == "Tomo" {
            // Close the selector when the Tomo window loses focus
            if isModelSelectorVisible {
                hideModelSelector()
            }
        }
    }

    @objc public func windowWillClose(_ notification: Notification) {}

    @objc public func windowDidMiniaturize(_ notification: Notification) {
        if let window = notification.object as? NSWindow, window.title == "Tomo" {
            // Clear the selector when the window is minimized
            if isModelSelectorVisible {
                hideModelSelector()
            }
        }
    }

    @objc private func handleWindowSettingsChanged(_ notification: Notification) {
        for window in NSApp.windows where window.title == "Tomo" {
            applyTrafficLightButtonSetting(to: window)
            applyWindowHoverSetting(to: window)
        }
    }

    internal func applyTrafficLightButtonSetting(to window: NSWindow) {
        let hideButtons = UserDefaults.standard.object(forKey: AppConfig.hideTrafficLightButtonsKey) as? Bool ?? false
        window.standardWindowButton(.closeButton)?.isHidden = hideButtons
        window.standardWindowButton(.miniaturizeButton)?.isHidden = hideButtons
        window.standardWindowButton(.zoomButton)?.isHidden = hideButtons
    }

    internal func applyWindowHoverSetting(to window: NSWindow) {
        let enableHover = UserDefaults.standard.bool(forKey: AppConfig.enableWindowHoverKey)
        if enableHover {
            window.level = NSWindow.Level.floating
        } else {
            window.level = NSWindow.Level.normal
        }
    }

    @objc private func applicationDidBecomeActive(_ notification: Notification) {
    }

    @objc private func applicationDidResignActive(_ notification: Notification) {
        // We don't automatically set isVisible = false here
        // as the app can resign active but the window might still be visible
        // The visibility toggle logic handles this better
    }

    @objc private func handleShowModelSelector(_ notification: Notification) {
        toggleModelSelector()
    }

    @MainActor
    private func getTomoWindow() -> NSWindow? {
        if let mainWindow = self.mainWindow, mainWindow.title == "Tomo" {
            return mainWindow
        }
        return NSApp.windows.first { $0.title == "Tomo" }
    }

    @MainActor
    private func showAndFocusTomoWindow() {
        // Always activate the application
        NSApp.activate(ignoringOtherApps: true)
        // It's good practice to ensure the current application is activated at the OS level
        NSRunningApplication.current.activate(options: [.activateAllWindows])

        if let specificWindow = getTomoWindow() {
            specificWindow.makeKeyAndOrderFront(nil) // Makes the window the main window for the app and orders it front
            specificWindow.orderFrontRegardless()    // Ensures it's front even if other app windows are in front

            if specificWindow.isMiniaturized {
                specificWindow.deminiaturize(nil)
            }
        }
        // If windowToShow is nil, the app is activated, but no specific window actions occur beyond activation.

        NotificationCenter.default.post(name: NSNotification.Name("FocusTextInput"), object: nil)
    }

    func toggleVisibility() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }

            if NSApp.isActive {
                // App is active
                let tomoWindow = self.getTomoWindow()

                                // If Tomo window exists and is visible on screen
                if let currentTomoWindow = tomoWindow, currentTomoWindow.isVisible {
                    // App is active and its main window is visible, so hide the app
                    NSApp.hide(nil)

                    // Clear the selector if it's open after hiding the app
                    if self.isModelSelectorVisible {
                        self.hideModelSelector()
                    }
                } else {
                    // App is active, but Tomo window is not visible (minimized, hidden, or doesn't exist yet)
                    // So, show and focus it (or just activate app if no Tomo window).
                    self.showAndFocusTomoWindow()
                }
            } else {
                // App is not active, so activate it and show/focus the Tomo window
                self.showAndFocusTomoWindow()
            }
        }
    }

    func makeVisible() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            let window = self.mainWindow ?? NSApp.windows.first
            let windowIsActuallyVisible = window?.isVisible ?? false

            // Only proceed if the app is not already visible
            if !windowIsActuallyVisible {
                // Activate the app and bring it to the foreground
                NSApp.activate(ignoringOtherApps: true)
                window?.makeKeyAndOrderFront(nil)

                // Ensure app is frontmost
                if let window = window {
                    window.orderFrontRegardless()
                    NSRunningApplication.current.activate(options: [.activateAllWindows])
                }
            } else {
                // Even if already visible, ensure it's frontmost
                NSApp.activate(ignoringOtherApps: true)
                if let window = self.mainWindow ?? NSApp.windows.first {
                    window.makeKeyAndOrderFront(nil)
                    window.orderFrontRegardless()
                    NSRunningApplication.current.activate(options: [.activateAllWindows])
                }
            }
        }
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    func openSettingsTab(_ tab: String) {
        desiredSettingsTab = tab
    }

    func toggleModelSelector() {
        // Prevent rapid identical actions, but allow mode switches
        let now = Date()
        let timeSinceLastAction = now.timeIntervalSince(lastSelectorActionTime)
        let currentAction = "toggleModel"

        // Only debounce if it's the same action repeated rapidly
        if timeSinceLastAction < 0.25 && lastSelectorAction == currentAction {
            return
        }

        lastSelectorActionTime = now
        lastSelectorAction = currentAction

        if isModelSelectorVisible && selectorMode == .models {
            // Model selector is open, hide it
            hideModelSelector()
        } else if isModelSelectorVisible && selectorMode == .personas {
            // Persona selector is open, switch to models with animation
            NotificationCenter.default.post(name: NSNotification.Name("SwitchToModels"), object: nil)
        } else {
            // Selector is closed, open with models
            selectorMode = .models
            isModelSelectorVisible = true
        }
    }

    func showPersonaSelector() {
        // Prevent rapid identical actions, but allow mode switches
        let now = Date()
        let timeSinceLastAction = now.timeIntervalSince(lastSelectorActionTime)
        let currentAction = "showPersona"

        // Only debounce if it's the same action repeated rapidly
        if timeSinceLastAction < 0.25 && lastSelectorAction == currentAction {
            return
        }

        lastSelectorActionTime = now
        lastSelectorAction = currentAction

        if isModelSelectorVisible && selectorMode == .personas {
            // Persona selector is open, hide it
            hideModelSelector()
        } else if isModelSelectorVisible && selectorMode == .models {
            // Model selector is open, switch to personas with animation
            NotificationCenter.default.post(name: NSNotification.Name("SwitchToPersonas"), object: nil)
        } else {
            // Selector is closed, open with personas
            selectorMode = .personas
            isModelSelectorVisible = true
        }
    }

    func hideModelSelector() {
        isModelSelectorVisible = false
        lastSelectorAction = "" // Reset action tracking when hiding
    }

    // MARK: - Text Search

    func showSearch() {
        // Close model selector if it's open to avoid UI conflicts
        hideModelSelector()

        searchService.showSearch(messages: chatAppState.chatViewModel.messages)
    }

    func hideSearch() {
        searchService.hideSearch()
        // Refocus the text input when search is dismissed
        NotificationCenter.default.post(name: NSNotification.Name("FocusTextInput"), object: nil)
    }

    // MARK: - NSWindowDelegate

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if sender.title == "Tomo" {
            // Instead of closing, hide the entire app to maintain window state
            NSApp.hide(nil)

            // Clear the selector if it's open after hiding the app
            if isModelSelectorVisible {
                hideModelSelector()
            }

            return false // Prevent actual closing
        }
        return true // Allow other windows to close normally
    }

    // MARK: - Window Positioning

    @MainActor
    private func moveWindowToPosition(_ position: WindowPositioningService.WindowPosition) {
        guard let window = getTomoWindow() else { return }
        windowPositioningService.moveWindow(to: position, window: window)
    }

    // MARK: - Message Observer Setup

    private func setupMessageObserver() {
        // Observe changes to the messages array to update search results
        chatAppState.chatViewModel.$messages
            .sink { [weak self] messages in
                self?.searchService.updateMessages(messages)
            }
            .store(in: &cancellables)
    }
}
