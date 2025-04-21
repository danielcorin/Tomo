//
//  AppState.swift
//  Atmos
//
//  Created by AI on 4/15/25.
//

import Foundation
import SwiftUI
import HotKey
import AppKit

@MainActor
class ChatAppState: ObservableObject {
    @Published var chatViewModel = ChatViewModel()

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
        chatViewModel.clearMessages()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    // Add any global app state here as needed
}

// Main AppState class
@MainActor
class AppState: ObservableObject {
    @Published var showSettings = false
    @Published var isVisible = true

    private var hotKey: HotKey?
    private var mainWindow: NSWindow?

    init() {
        setupHotKey()

        // Set up window notification observers
        NotificationCenter.default.addObserver(self, selector: #selector(windowDidBecomeMain(_:)), name: NSWindow.didBecomeMainNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(windowWillClose(_:)), name: NSWindow.willCloseNotification, object: nil)
    }

    @objc private func windowDidBecomeMain(_ notification: Notification) {
        if let window = notification.object as? NSWindow {
            // Store reference to the main window
            mainWindow = window

            // Configure window appearance
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.backgroundColor = .clear
            window.isOpaque = false
            window.hasShadow = true
            window.level = NSWindow.Level.floating
            window.isMovableByWindowBackground = true
            window.styleMask.insert(.resizable)
            window.standardWindowButton(.closeButton)?.isHidden = true
            window.standardWindowButton(.miniaturizeButton)?.isHidden = true
            window.standardWindowButton(.zoomButton)?.isHidden = true

            // Set min size
            window.minSize = NSSize(width: 280, height: 420)
        }
    }

    @objc private func windowWillClose(_ notification: Notification) {
        if let window = notification.object as? NSWindow {
            // Hide window instead of closing it
            window.orderOut(nil)
            self.isVisible = false
        }
    }

    private func setupHotKey() {
        hotKey = HotKey(key: .space, modifiers: [.control, .option])
        hotKey?.keyDownHandler = { [weak self] in
            self?.toggleVisibility()
        }
    }

    func toggleVisibility() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }

            self.isVisible.toggle()

            let window = self.mainWindow ?? NSApp.windows.first

            if self.isVisible {
                NSApp.activate(ignoringOtherApps: true)
                window?.makeKeyAndOrderFront(nil)
            } else {
                window?.orderOut(nil)
            }
        }
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }
}
