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

    init() {
        // Add initial messages for demo
        let userQuestion1 = Message(
            role: .user,
            content: "What's the best way to learn programming?"
        )

        let assistantResponse1 = Message(
            role: .assistant,
            content: "The best way to learn programming is by building projects that interest you. Start small, be consistent, and don't be afraid to make mistakes. Reading documentation and tutorials is helpful, but nothing beats hands-on experience."
        )

        let userQuestion2 = Message(
            role: .user,
            content: "How much time should I spend coding each day?"
        )

        let assistantResponse2 = Message(
            role: .assistant,
            content: "Even 30 minutes of focused coding daily is better than occasional marathon sessions. Consistency is key. As you build the habit, you can gradually increase your time. Remember that regular practice, problem-solving, and reflection on what you've learned will help you progress steadily."
        )

        messages.append(userQuestion1)
        messages.append(assistantResponse1)
        messages.append(userQuestion2)
        messages.append(assistantResponse2)
    }

    func sendMessage() {
        guard !newMessageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return
        }

        let userMessage = Message(role: .user, content: newMessageText)
        messages.append(userMessage)

        // Clear the input field
        let sentMessageText = newMessageText // Keep original text if needed later
        newMessageText = ""

        // Prepare for streaming response
        isProcessing = true
        let assistantMessage = Message(role: .assistant, content: "") // Start with empty content
        messages.append(assistantMessage)
        let assistantMessageIndex = messages.count - 1 // Index of the message we will update

        // Simulate streaming response
        Task {
            let responseOptions = [
                "Building small projects consistently is the best approach. Try creating something that solves a problem you have. This hands-on experience will reinforce concepts and keep you motivated throughout the learning process.",
                "Try breaking down larger concepts into smaller pieces. Understanding fundamentals deeply will help you progress faster. When you master the basics, more complex topics become much easier to grasp and implement in your projects.",
                "Pair programming with someone more experienced can accelerate your learning significantly. You'll pick up best practices, learn efficient debugging techniques, and gain insights into professional development workflows that might take years to discover on your own.",
                "Reading the documentation of libraries you use is invaluable. It's often better than tutorial content because it provides the most accurate and up-to-date information directly from the creators. This habit will serve you well throughout your programming career."
            ]
            let fullResponse = responseOptions.randomElement() ?? "That's a great question. Keep exploring and learning!"
            let words = fullResponse.split(separator: " ").map { String($0) }

            for word in words {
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
}
