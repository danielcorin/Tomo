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
        let sentMessage = newMessageText
        newMessageText = ""

        // Simulate a response
        isProcessing = true

        // Simulate network delay
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            guard let self = self else { return }

            let responseOptions = [
                "Building small projects consistently is the best approach. Try creating something that solves a problem you have.",
                "Try breaking down larger concepts into smaller pieces. Understanding fundamentals deeply will help you progress faster.",
                "Pair programming with someone more experienced can accelerate your learning significantly.",
                "Reading the documentation of libraries you use is invaluable. It's often better than tutorial content."
            ]

            let randomResponse = responseOptions.randomElement() ?? "That's a great question. Keep exploring and learning!"

            let responseMessage = Message(
                role: .assistant,
                content: randomResponse
            )

            self.messages.append(responseMessage)
            self.isProcessing = false
        }
    }
}
