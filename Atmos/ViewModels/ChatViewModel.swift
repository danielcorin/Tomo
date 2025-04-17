//
//  ChatViewModel.swift
//  Atmos
//
//  Created by AI on 4/15/25.
//

import Foundation
import SwiftUI

@MainActor
class ChatViewModel: ObservableObject {
    @Published var messages: [Message] = []
    @Published var newMessageText: String = ""
    @Published var isProcessing = false
    @Published var selectedImages: [NSImage] = []
    @Published var editedImages: [NSImage: NSImage] = [:]

    // Task to track the current streaming response
    private var streamingTask: Task<Void, Never>?

    init() {
        // Initialize with empty chat instead of sample messages

        // Observe the StopStreaming notification
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleStopStreaming),
            name: NSNotification.Name("StopStreaming"),
            object: nil
        )
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func handleStopStreaming() {
        if isProcessing {
            truncateResponse()
        }
    }

    func sendMessage() {
        guard !newMessageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !selectedImages.isEmpty else {
            return
        }

        // Use edited images when available
        let imagesToSend = selectedImages.map { getImageToSend($0) }

        let userMessage = Message(role: .user, content: newMessageText, images: imagesToSend)
        messages.append(userMessage)

        // Clear the input field and images
        let sentMessageText = newMessageText // Keep original text if needed later
        newMessageText = ""
        selectedImages.removeAll()

        // Prepare for streaming response
        isProcessing = true
        let assistantMessage = Message(role: .assistant, content: "") // Start with empty content
        messages.append(assistantMessage)
        let assistantMessageIndex = messages.count - 1 // Index of the message we will update

        // Simulate streaming response
        streamingTask = Task {
            let responseOptions = [
                "Building small projects consistently is the best approach. Try creating something that solves a problem you have. This hands-on experience will reinforce concepts and keep you motivated throughout the learning process.",
                "Try breaking down larger concepts into smaller pieces. Understanding fundamentals deeply will help you progress faster. When you master the basics, more complex topics become much easier to grasp and implement in your projects.",
                "Pair programming with someone more experienced can accelerate your learning significantly. You'll pick up best practices, learn efficient debugging techniques, and gain insights into professional development workflows that might take years to discover on your own.",
                "Reading the documentation of libraries you use is invaluable. It's often better than tutorial content because it provides the most accurate and up-to-date information directly from the creators. This habit will serve you well throughout your programming career."
            ]
            let fullResponse = responseOptions.randomElement() ?? "That's a great question. Keep exploring and learning!"
            let words = fullResponse.split(separator: " ").map { String($0) }

            for word in words {
                // Check if the task was cancelled
                if Task.isCancelled {
                    await MainActor.run {
                        messages[assistantMessageIndex].content += " [truncated]"
                        messages[assistantMessageIndex].wasTruncated = true
                        isProcessing = false
                    }
                    return
                }

                // Ensure we are still on the main thread to update @Published property
                await MainActor.run {
                    // Append word to the existing message content
                    messages[assistantMessageIndex].content += word + " "
                }
                // Simulate delay between tokens (words)
                try? await Task.sleep(nanoseconds: 50_000_000) // 0.05 seconds delay
            }

            // Trim trailing space and finish processing
            await MainActor.run {
                 messages[assistantMessageIndex].content = messages[assistantMessageIndex].content.trimmingCharacters(in: .whitespaces)
                 isProcessing = false
            }
        }
    }

    func truncateResponse() {
        streamingTask?.cancel()
        streamingTask = nil
        // The task will handle adding the truncated indicator when cancelled
    }

    func clearMessages() {
        messages.removeAll()
        newMessageText = ""
        selectedImages.removeAll()
        editedImages.removeAll()
        isProcessing = false
        streamingTask?.cancel()
        streamingTask = nil
    }

    func addImage(_ image: NSImage) {
        selectedImages.append(image)
    }

    func removeImage(at index: Int) {
        guard index < selectedImages.count else { return }
        let image = selectedImages[index]
        editedImages.removeValue(forKey: image)
        selectedImages.remove(at: index)
    }

    func updateEditedImage(original: NSImage, edited: NSImage) {
        editedImages[original] = edited
    }

    func getImageToSend(_ original: NSImage) -> NSImage {
        return editedImages[original] ?? original
    }
}
