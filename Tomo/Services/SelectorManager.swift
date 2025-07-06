import Foundation
import SwiftUI
import OSLog

@MainActor
class SelectorManager: ObservableObject {
    @Published var isModelSelectorVisible = false
    @Published var selectorMode: SelectorMode = .models

    private var lastSelectorActionTime: Date = Date.distantPast
    private var lastSelectorAction: String = ""
    private let logger = Logger(subsystem: "com.wvlen.Tomo", category: "SelectorManager")

    init() {
        setupNotifications()
    }

    private func setupNotifications() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleShowModelSelector(_:)),
            name: NSNotification.Name("ShowModelSelector"),
            object: nil
        )
    }

    @objc private func handleShowModelSelector(_ notification: Notification) {
        toggleModelSelector()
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

    deinit {
        NotificationCenter.default.removeObserver(self)
    }
}
