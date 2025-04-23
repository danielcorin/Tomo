//
//  ChatViewModel.swift
//  Atmos
//
//  Created by AI on 4/15/25.
//

import Foundation
import SwiftUI
import SwiftOpenAI

@MainActor
class ChatViewModel: ObservableObject {
    @Published var messages: [Message] = []
    @Published var newMessageText: String = ""
    @Published var isProcessing = false
    @Published var selectedImages: [NSImage] = []
    @Published var errorMessage: String? = nil

    // Current model being used - get from service instead of hardcoding
    private var currentModel: String {
        return openAIService.model
    }

    // Task to track the current streaming response
    private var streamingTask: Task<Void, Never>?

    // Reference to our OpenAI service
    private let openAIService = OpenAIService.shared()

    init() {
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

        let userMessage = Message(role: .user, content: newMessageText, images: selectedImages)
        messages.append(userMessage)

        // Clear the input field and images
        _ = newMessageText
        newMessageText = ""
        selectedImages.removeAll()

        // Prepare for streaming response
        isProcessing = true
        let assistantMessage = Message(role: .assistant, content: "", modelName: currentModel, isWaitingForResponse: true)
        messages.append(assistantMessage)
        let assistantMessageIndex = messages.count - 1 // Index of the message we will update

        // First check if OpenAI service is configured
        guard openAIService.isConfigured else {
            messages[assistantMessageIndex].content = "Error: OpenAI API is not configured. Please add your API key in Settings."
            isProcessing = false
            return
        }

        // Convert our app Message objects to OpenAI message objects
        let openAIMessages = convertToOpenAIMessages()

        // Stream the response from the API
        streamingTask = Task {
            do {
                // Get the streaming response from OpenAI
                let stream = try await openAIService.streamChat(messages: openAIMessages)

                // Mark that we received the first response
                await MainActor.run {
                    messages[assistantMessageIndex].isWaitingForResponse = false
                }

                for try await chunkObject in stream {
                    // Extract content from the response chunk
                    if let content = chunkObject.choices?.first?.delta?.content {
                        await MainActor.run {
                            messages[assistantMessageIndex].content += content
                        }
                    }
                }

                // Complete the response
                await MainActor.run {
                    isProcessing = false
                }
            } catch {
                await MainActor.run {
                    messages[assistantMessageIndex].content = "Error: \(error.localizedDescription)"
                    isProcessing = false
                    errorMessage = error.localizedDescription
                }
            }
        }
    }

    // Convert our app's Message objects to OpenAI's Message format
    private func convertToOpenAIMessages() -> [ChatCompletionParameters.Message] {
        return messages.compactMap { message in
            let role: ChatCompletionParameters.Message.Role

            switch message.role {
            case .user:
                role = .user
            case .assistant:
                role = .assistant
            case .system:
                role = .system
            }

            if message.images.isEmpty {
                // Text-only message
                return ChatCompletionParameters.Message(
                    role: role,
                    content: .text(message.content)
                )
            } else {
                // Message with images - create a content array with text and images
                var contentArray: [ChatCompletionParameters.Message.ContentType.MessageContent] = []

                // Add text content if not empty
                if !message.content.isEmpty {
                    contentArray.append(.text(message.content))
                }

                // Add images
                for image in message.images {
                    // Convert NSImage to base64 string and create a data URL with appropriate MIME type
                    if let base64String = image.base64EncodedString() {
                        // Determine image format and set appropriate MIME type
                        let mimeType = image.determineMimeType()
                        if let imageUrl = URL(string: "data:\(mimeType);base64,\(base64String)") {
                            contentArray.append(.imageUrl(.init(url: imageUrl, detail: "low")))
                        }
                    }
                }

                return ChatCompletionParameters.Message(
                    role: role,
                    content: .contentArray(contentArray)
                )
            }
        }
    }

    func truncateResponse() {
        streamingTask?.cancel()
        streamingTask = nil

        // Explicitly mark the last message as truncated
        if let lastMessageIndex = messages.indices.last,
           messages[lastMessageIndex].role == .assistant {
            messages[lastMessageIndex].wasTruncated = true
            isProcessing = false
        }
    }

    func clearMessages() {
        messages.removeAll()
        newMessageText = ""
        selectedImages.removeAll()
        isProcessing = false
        streamingTask?.cancel()
        streamingTask = nil
    }

    func addImage(_ image: NSImage) {
        selectedImages.append(image)
    }

    func removeImage(at index: Int) {
        guard index < selectedImages.count else { return }
        selectedImages.remove(at: index)
    }
}

// MARK: - NSImage Extensions
extension NSImage {
    func base64EncodedString() -> String? {
        // Create a representation of appropriate size
        let imageSize = self.size
        guard let cgImage = self.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }

        let imageRep = NSBitmapImageRep(cgImage: cgImage)
        imageRep.size = imageSize

        // Convert to JPEG with compression for faster transfer
        guard let jpegData = imageRep.representation(using: .jpeg, properties: [.compressionFactor: 0.7]) else { return nil }

        return jpegData.base64EncodedString()
    }

    func determineMimeType() -> String {
        // Now using JPEG for all images
        return "image/jpeg"
    }
}
