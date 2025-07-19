import Foundation
import OSLog
import SwiftUI

@MainActor
class TextCaptureManager: ObservableObject {
    private let textCaptureService = TextCaptureService()
    private let logger = Logger(subsystem: "com.wvlen.Tomo", category: "TextCaptureManager")

    weak var chatViewModel: ChatViewModel?
    weak var windowManager: WindowManager?

    init() {
        setupNotifications()
    }

    private func setupNotifications() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleClearChat),
            name: NSNotification.Name("ClearChat"),
            object: nil
        )
    }

    @objc private func handleClearChat() {
        guard let chatViewModel = chatViewModel else { return }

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
                    chatViewModel?.addCapturedText(capturedText)
                }

                // Make the app visible to show the captured text
                windowManager?.makeVisible()

                // Focus the chat input
                NotificationCenter.default.post(name: NSNotification.Name("FocusTextInput"), object: nil)
            } catch {
                logger.error("Error capturing text: \(error.localizedDescription)")

                // Only show the app for errors that might need user attention
                if let captureError = error as? TextCaptureService.TextCaptureError,
                   captureError == .accessibilityPermissionDenied
                {
                    windowManager?.makeVisible()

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
