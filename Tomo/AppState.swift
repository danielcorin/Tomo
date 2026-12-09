//
//  AppState.swift
//  Tomo
//

import AppKit
import Combine
import Foundation
import HotKey
import KeyboardShortcuts
import OSLog
import SwiftUI

@MainActor
class ChatAppState: ObservableObject {
    @Published var chatViewModel = ChatViewModel(historyRecorder: ConversationHistoryRecorder())
    private let textCaptureManager = TextCaptureManager()
    private let logger = Logger(subsystem: AppConfig.loggingSubsystem, category: "ChatAppState")

    // Reference to the parent AppState for manager access
    weak var parentAppState: AppState?

    init() {
        textCaptureManager.chatViewModel = chatViewModel
    }

    func captureSelectedText() {
        textCaptureManager.captureSelectedText()
    }

    func setupWindowManager(_ windowManager: WindowManager) {
        textCaptureManager.windowManager = windowManager
    }
}

// Main AppState class
@MainActor
class AppState: NSObject, ObservableObject, NSWindowDelegate {
    static let shared = AppState()

    @Published var chatAppState = ChatAppState()
    @Published var searchService = SearchService()
    @Published var desiredSettingsTab: String = UserDefaults.standard.string(forKey: AppConfig.lastSelectedSettingsTabKey) ?? "Providers"

    // Manager instances
    private let windowManager = WindowManager()
    private let keyboardShortcutsManager = KeyboardShortcutsManager()
    private let selectorManager = SelectorManager()

    // Expose selector state through computed properties
    var isModelSelectorVisible: Bool {
        get { selectorManager.isModelSelectorVisible }
        set { selectorManager.isModelSelectorVisible = newValue }
    }

    var selectorMode: SelectorMode {
        get { selectorManager.selectorMode }
        set { selectorManager.selectorMode = newValue }
    }

    private var cancellables = Set<AnyCancellable>()

    override private init() {
        super.init()
        setupManagers()
        setupMessageObserver()
        setupSelectorObserver()
    }

    private func setupManagers() {
        // Setup references between managers and app state
        chatAppState.parentAppState = self
        chatAppState.setupWindowManager(windowManager)

        windowManager.appState = self
        keyboardShortcutsManager.appState = self
        keyboardShortcutsManager.windowManager = windowManager

        // Propagate changes from searchService to ensure UI updates
        searchService.objectWillChange
            .sink { [weak self] _ in
                DispatchQueue.main.async {
                    self?.objectWillChange.send()
                }
            }
            .store(in: &cancellables)
    }

    private func setupSelectorObserver() {
        // Forward selector state changes to trigger UI updates
        selectorManager.objectWillChange
            .sink { [weak self] _ in
                DispatchQueue.main.async {
                    self?.objectWillChange.send()
                }
            }
            .store(in: &cancellables)
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - Public Interface

    func makeVisible() {
        windowManager.makeVisible()
    }

    func hide() {
        NSApp.hide(nil)
        hideModelSelector()
    }

    func toggleVisibility() {
        windowManager.toggleVisibility()
    }

    func moveWindow(to position: String) throws {
        let destination: WindowPositioningService.WindowPosition
        switch position.lowercased() {
        case "left": destination = .left
        case "right": destination = .right
        case "top": destination = .top
        case "bottom": destination = .bottom
        default:
            throw CompanionError.invalidArgument(
                "Window position must be left, right, top, or bottom."
            )
        }
        windowManager.moveWindowToPosition(destination)
    }

    func openSettingsTab(_ tab: String) {
        desiredSettingsTab = tab
    }

    func toggleModelSelector() {
        selectorManager.toggleModelSelector()
    }

    func showPersonaSelector() {
        selectorManager.showPersonaSelector()
    }

    func hideModelSelector() {
        selectorManager.hideModelSelector()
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
        NotificationCenter.default.post(name: .focusTextInput, object: nil)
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
