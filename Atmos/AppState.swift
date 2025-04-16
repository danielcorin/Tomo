//
//  AppState.swift
//  Atmos
//
//  Created by AI on 4/15/25.
//

import Foundation
import SwiftUI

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
