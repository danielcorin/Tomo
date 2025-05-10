//
//  ChatViewModel.swift
//  Atmos
//
//  Created by AI on 4/15/25.
//

import Foundation
import SwiftUI
import SwiftOpenAI

// Create a struct to hold both the image and its timestamp
struct ImageWithTimestamp {
    let image: NSImage
    let timestamp: Date
}

@MainActor
class ChatViewModel: ObservableObject {
    @Published var messages: [Message] = []
    @Published var newMessageText: String = ""
    @Published var isProcessing = false
    @Published var selectedImages: [NSImage] = []
    @Published var selectedImageTimestamps: [Date] = []  // To track when each image was added
    @Published var selectedTexts: [CapturedText] = []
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
        guard !newMessageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !selectedImages.isEmpty || !selectedTexts.isEmpty else {
            return
        }

        // Create a content string that includes the message text and any captured text snippets
        var fullContent = newMessageText

        // Add captured text snippets to the message if any exist
        if !selectedTexts.isEmpty {
            if !fullContent.isEmpty {
                fullContent += "\n\n"
            }

            for (index, capturedText) in selectedTexts.enumerated() {
                fullContent += "Text from \(capturedText.sourceApp):\n```\n\(capturedText.text)\n```"

                if index < selectedTexts.count - 1 {
                    fullContent += "\n\n"
                }
            }
        }

        // Store current values for use in async context
        let messageText = fullContent
        let currentImages = selectedImages

        // Use Task to move state updates out of the view update cycle
        Task { @MainActor in
            let userMessage = Message(role: .user, content: messageText, images: currentImages)
            messages.append(userMessage)

            // Clear the input field, images, and texts
            newMessageText = ""
            selectedImages.removeAll()
            selectedImageTimestamps.removeAll()
            selectedTexts.removeAll()

            // Prepare for streaming response
            isProcessing = true
            let assistantMessage = Message(role: .assistant, content: "", modelName: currentModel)
            messages.append(assistantMessage)
            let assistantMessageIndex = messages.count - 1 // Index of the message we will update

            // First check if OpenAI service is configured
            guard openAIService.isConfigured else {
                messages[assistantMessageIndex].content = "OpenAI API is not configured. Please add your API key in Settings."
                messages[assistantMessageIndex].error = "API not configured"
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
                        messages[assistantMessageIndex].error = error.localizedDescription
                        isProcessing = false
                        errorMessage = error.localizedDescription
                    }
                }
            }
        }
    }

    // Convert our app's Message objects to OpenAI's Message format
    private func convertToOpenAIMessages() -> [ChatCompletionParameters.Message] {
        var openAIMessages: [ChatCompletionParameters.Message] = []

        // Add system prompt if available
        let systemPrompt = UserDefaults.standard.string(forKey: APIConfig.systemPromptKey) ?? ""
        if !systemPrompt.isEmpty {
            openAIMessages.append(ChatCompletionParameters.Message(
                role: .system,
                content: .text(systemPrompt)
            ))
        }

        // Add regular messages
        let convertedMessages = messages.compactMap { message -> ChatCompletionParameters.Message? in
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

        openAIMessages.append(contentsOf: convertedMessages)
        return openAIMessages
    }

    func truncateResponse() {
        streamingTask?.cancel()
        streamingTask = nil

        // Move state updates to a Task
        Task { @MainActor in
            // Explicitly mark the last message as truncated
            if let lastMessageIndex = messages.indices.last,
               messages[lastMessageIndex].role == .assistant {
                messages[lastMessageIndex].wasTruncated = true
                isProcessing = false
            }
        }
    }

    func clearMessages() {
        // Cancel any ongoing tasks
        streamingTask?.cancel()
        streamingTask = nil

        // Move state updates to a Task
        Task { @MainActor in
            messages.removeAll()
            newMessageText = ""
            selectedImages.removeAll()
            selectedImageTimestamps.removeAll()
            selectedTexts.removeAll()
            isProcessing = false
        }
    }

    func addImage(_ image: NSImage) {
        Task { @MainActor in
            selectedImages.append(image)
            selectedImageTimestamps.append(Date())
        }
    }

    func removeImage(at index: Int) {
        guard index < selectedImages.count else { return }

        Task { @MainActor in
            selectedImages.remove(at: index)

            // Also remove the corresponding timestamp
            if index < selectedImageTimestamps.count {
                selectedImageTimestamps.remove(at: index)
            }
        }
    }

    func addCapturedText(_ capturedText: CapturedText) {
        Task { @MainActor in
            selectedTexts.append(capturedText)
        }
    }

    func removeCapturedText(at index: Int) {
        guard index < selectedTexts.count else { return }

        Task { @MainActor in
            selectedTexts.remove(at: index)
        }
    }

    // MARK: - Regeneration Functions
    func regenerateResponse(forMessageId messageId: UUID) {
        // Find the assistant message with the given ID
        guard let assistantIndex = messages.firstIndex(where: { $0.id == messageId && $0.role == .assistant }),
              assistantIndex > 0, // Make sure it's not the first message
              messages[assistantIndex - 1].role == .user // Make sure previous message is from user
        else {
            return
        }

        // Cancel any ongoing streaming
        streamingTask?.cancel()
        streamingTask = nil

        // Use Task to move state updates out of the view update cycle
        Task { @MainActor in
            // Remove all messages after and including the assistant message
            let messagesToKeep = messages[0..<assistantIndex]
            messages = Array(messagesToKeep)

            // Send the message again to regenerate the response
            isProcessing = true
            let assistantMessage = Message(role: .assistant, content: "", modelName: currentModel)
            messages.append(assistantMessage)

            // Check if OpenAI service is configured
            guard openAIService.isConfigured else {
                messages[messages.count - 1].content = "OpenAI API is not configured. Please add your API key in Settings."
                messages[messages.count - 1].error = "API not configured"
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

                    for try await chunkObject in stream {
                        // Extract content from the response chunk
                        if let content = chunkObject.choices?.first?.delta?.content {
                            await MainActor.run {
                                messages[messages.count - 1].content += content
                            }
                        }
                    }

                    // Complete the response
                    await MainActor.run {
                        isProcessing = false
                    }
                } catch {
                    await MainActor.run {
                        messages[messages.count - 1].content = "Error: \(error.localizedDescription)"
                        messages[messages.count - 1].error = error.localizedDescription
                        isProcessing = false
                        errorMessage = error.localizedDescription
                    }
                }
            }
        }
    }

    // MARK: - Delete Message Pair
    func deleteMessagePair(messageId: UUID) {
        // Find the message with the given ID
        guard let messageIndex = messages.firstIndex(where: { $0.id == messageId }) else {
            return
        }

        // Move state updates to a Task
        Task { @MainActor in
            // Cancel any ongoing streaming if deleting current processing message
            if isProcessing && messageIndex == messages.count - 1 {
                streamingTask?.cancel()
                streamingTask = nil
                isProcessing = false
            }

            // Delete based on index parity
            if messageIndex % 2 == 0 { // Even index
                // Make sure there's a message after this one to delete
                if messageIndex + 1 < messages.count {
                    // Delete the next message first, then the current one
                    messages.remove(at: messageIndex + 1)
                    messages.remove(at: messageIndex)
                } else {
                    // Just delete the current message if there's no next one
                    messages.remove(at: messageIndex)
                }
            } else { // Odd index
                // Make sure there's a message before this one to delete
                if messageIndex > 0 {
                    // Delete the current message first, then the previous one
                    messages.remove(at: messageIndex)
                    messages.remove(at: messageIndex - 1)
                } else {
                    // Just delete the current message if there's no previous one
                    messages.remove(at: messageIndex)
                }
            }
        }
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

// MARK: - Preview Elements
enum PreviewElementType {
    case image
    case text
}

struct PreviewElement: Identifiable {
    let id = UUID()
    let type: PreviewElementType
    let index: Int?
    let timestamp: Date
}

extension ChatViewModel {
    /// Returns a combined array of image and text preview elements, sorted by timestamp (newest first)
    func getCombinedPreviewElements() -> [PreviewElement] {
        var elements: [PreviewElement] = []

        // Add image elements with their timestamps
        for (index, _) in selectedImages.enumerated() {
            // Get the real timestamp if available, otherwise use a fallback
            let timestamp = index < selectedImageTimestamps.count ?
                selectedImageTimestamps[index] :
                Date().addingTimeInterval(-Double(selectedImages.count - index))

            elements.append(PreviewElement(
                type: .image,
                index: index,
                timestamp: timestamp
            ))
        }

        // Add text elements with their timestamps
        for (index, text) in selectedTexts.enumerated() {
            elements.append(PreviewElement(
                type: .text,
                index: index,
                timestamp: text.timestamp
            ))
        }

        // Sort by timestamp descending (newest first)
        return elements.sorted { $0.timestamp > $1.timestamp }
    }
}
