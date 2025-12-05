//
//  ChatViewModel.swift
//  Tomo
//
//  Created by AI on 4/15/25.
//

import Foundation
import SwiftOpenAI
import SwiftUI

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
    @Published var selectedImageTimestamps: [Date] = [] // To track when each image was added
    @Published var selectedSourceApps: [String] = [] // To track which app each image came from
    @Published var selectedBundleIdentifiers: [String?] = [] // To track bundle identifier for each image
    @Published var selectedTexts: [CapturedText] = []
    @Published var errorMessage: String? = nil

    // Deletion confirmation state
    @Published var isInDeletionConfirmationMode = false
    @Published var messagePairPendingDeletion: Set<UUID> = []

    // Current model being used - get from service instead of hardcoding
    private var currentModel: String {
        return openAIService.model
    }

    // Public property to expose the current model name
    var selectedModelName: String {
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

        // Observe OpenAI service reload to update model name
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleOpenAIServiceReloaded),
            name: NSNotification.Name("OpenAIServiceReloaded"),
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

    @objc private func handleOpenAIServiceReloaded() {
        // Force update of the selectedModelName by triggering a view update
        // This will cause the computed property to be re-evaluated
        objectWillChange.send()
    }

    func sendMessage() {
        guard !newMessageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !selectedImages.isEmpty || !selectedTexts.isEmpty else {
            return
        }

        // Cancel any pending deletion when sending a new message
        cancelDeletionConfirmation()

        let fullContent = newMessageText
        let messageText = fullContent
        let currentImages = selectedImages
        let currentTimestamps = selectedImageTimestamps
        let currentSourceApps = selectedSourceApps
        let currentBundleIdentifiers = selectedBundleIdentifiers
        let currentTexts = selectedTexts

        Task { @MainActor in
            let messageImages: [MessageImage] = zip(zip(zip(currentImages, currentTimestamps), currentSourceApps), currentBundleIdentifiers).map { data, bundleIdentifier in
                let ((image, timestamp), sourceApp) = data
                return MessageImage(image: image, sourceApp: sourceApp, bundleIdentifier: bundleIdentifier, timestamp: timestamp)
            }

            let messageTexts: [MessageText] = currentTexts.map { capturedText in
                MessageText(
                    text: capturedText.text,
                    sourceApp: capturedText.sourceApp,
                    bundleIdentifier: capturedText.bundleIdentifier,
                    timestamp: capturedText.timestamp
                )
            }

            let userMessage = Message(
                role: .user,
                content: messageText,
                timestamp: Date(),
                wasTruncated: false,
                messageImages: messageImages,
                texts: messageTexts
            )

            messages.append(userMessage)

            newMessageText = ""
            selectedImages.removeAll()
            selectedImageTimestamps.removeAll()
            selectedSourceApps.removeAll()
            selectedBundleIdentifiers.removeAll()
            selectedTexts.removeAll()

            await startStreamingResponse()
        }
    }

    // Convert our app's Message objects to OpenAI's Message format
    private func convertToOpenAIMessages() -> [ChatCompletionParameters.Message] {
        var openAIMessages: [ChatCompletionParameters.Message] = []

        // Add system prompt if available
        let systemPrompt = PersonaManager.shared.currentSystemPrompt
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

            // Prepare the message content
            var messageContent = message.content

            // If this is a user message with texts, append them to the content
            if role == .user, !message.texts.isEmpty {
                // Add a separator if there's already content
                if !messageContent.isEmpty {
                    messageContent += "\n\n"
                }

                // Append each text with its source
                for textItem in message.texts {
                    messageContent += "<captured_text><source_app>\(textItem.sourceApp)</source_app><content>\(textItem.text)</content></captured_text>\n\n"
                }

                // Remove trailing newlines
                messageContent = messageContent.trimmingCharacters(in: .whitespacesAndNewlines)
            }

            if message.images.isEmpty {
                // Text-only message
                return ChatCompletionParameters.Message(
                    role: role,
                    content: .text(messageContent)
                )
            } else {
                // Message with images - create a content array with text and images
                var contentArray: [ChatCompletionParameters.Message.ContentType.MessageContent] = []

                // Add text content if not empty
                if !messageContent.isEmpty {
                    contentArray.append(.text(messageContent))
                }

                // Add images
                for messageImage in message.images {
                    // Convert NSImage to base64 string and create a data URL with appropriate MIME type
                    if let base64String = messageImage.image.base64EncodedString() {
                        // Determine image format and set appropriate MIME type
                        let mimeType = messageImage.image.determineMimeType()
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

    // Truncate current assistant response when user stops streaming
    func truncateResponse() {
        // Cancel the streaming task
        streamingTask?.cancel()
        streamingTask = nil

        // Set the wasTruncated flag if this is the last message and it's from the assistant
        guard !messages.isEmpty,
              let lastMessage = messages.last,
              lastMessage.role == .assistant
        else {
            isProcessing = false
            return
        }

        // If the message is empty (no content received yet), remove both assistant and user message
        if lastMessage.content.isEmpty {
            messages.removeLast() // Remove assistant message

            // Also remove the preceding user message if it exists and repopulate input
            if !messages.isEmpty, messages.last?.role == .user {
                let userMessage = messages.removeLast()

                // Repopulate the input fields with the deleted user message
                newMessageText = userMessage.content

                // Restore images if any
                selectedImages = userMessage.images.map { $0.image }
                selectedImageTimestamps = userMessage.images.map { $0.timestamp }
                selectedSourceApps = userMessage.images.map { $0.sourceApp }
                selectedBundleIdentifiers = userMessage.images.map { $0.bundleIdentifier }

                // Restore texts if any
                selectedTexts = userMessage.texts.map { messageText in
                    CapturedText(
                        text: messageText.text,
                        sourceApp: messageText.sourceApp,
                        bundleIdentifier: messageText.bundleIdentifier,
                        timestamp: messageText.timestamp
                    )
                }
            }
        } else {
            // Mark as truncated if content was received
            messages[messages.count - 1].wasTruncated = true
        }

        isProcessing = false
    }

    // Allows clearing all messages
    func clearMessages() {
        if messages.isEmpty {
            // If there are no messages, also clear the input text and any selected attachments.
            newMessageText = ""
            selectedImages.removeAll()
            selectedImageTimestamps.removeAll()
            selectedSourceApps.removeAll()
            selectedBundleIdentifiers.removeAll()
            selectedTexts.removeAll()
        } else {
            // Otherwise, just clear the messages.
            messages = []
        }
    }

    // MARK: - Image Handling

    func addImage(_ image: NSImage, sourceApp: String = NSWorkspace.shared.frontmostApplication?.localizedName ?? "Unknown App") {
        let bundleIdentifier = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        Task { @MainActor in
            selectedImages.append(image)
            selectedImageTimestamps.append(Date())
            selectedSourceApps.append(sourceApp)
            selectedBundleIdentifiers.append(bundleIdentifier)
        }
    }

    func removeImage(at index: Int) {
        guard index < selectedImages.count else { return }

        Task { @MainActor in
            selectedImages.remove(at: index)

            // Also remove the corresponding timestamp and source app
            if index < selectedImageTimestamps.count {
                selectedImageTimestamps.remove(at: index)
            }

            if index < selectedSourceApps.count {
                selectedSourceApps.remove(at: index)
            }

            if index < selectedBundleIdentifiers.count {
                selectedBundleIdentifiers.remove(at: index)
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
        guard let assistantIndex = messages.firstIndex(where: { $0.id == messageId && $0.role == .assistant }),
              assistantIndex > 0,
              messages[assistantIndex - 1].role == .user
        else {
            return
        }

        streamingTask?.cancel()
        streamingTask = nil

        Task { @MainActor in
            let messagesToKeep = messages[0 ..< assistantIndex]
            messages = Array(messagesToKeep)

            await startStreamingResponse()
        }
    }

    private func startStreamingResponse() async {
        guard openAIService.isConfigured else {
            isProcessing = true
            var assistantMessage = Message(role: .assistant, content: "OpenAI API is not configured. Please add your API key in Settings.", images: [], modelName: currentModel, personaId: PersonaManager.shared.selectedPersona?.id)
            assistantMessage.error = "API not configured"
            messages.append(assistantMessage)
            isProcessing = false
            return
        }

        // Convert messages BEFORE adding the assistant message
        let openAIMessages = convertToOpenAIMessages()

        // Now add the assistant message for UI purposes
        isProcessing = true
        let assistantMessage = Message(role: .assistant, content: "", images: [], modelName: currentModel, personaId: PersonaManager.shared.selectedPersona?.id)
        messages.append(assistantMessage)
        let assistantMessageIndex = messages.count - 1

        streamingTask = Task {
            do {
                let stream = try await openAIService.streamChat(messages: openAIMessages)

                var chunkCount = 0
                for try await chunkObject in stream {
                    chunkCount += 1
                    if let content = chunkObject.choices?.first?.delta?.content {
                        await MainActor.run {
                            // Check bounds in case messages were deleted during streaming
                            if assistantMessageIndex < messages.count {
                                messages[assistantMessageIndex].content += content
                            }
                        }
                    }
                }

                await MainActor.run {
                    isProcessing = false
                }
            } catch {
                await MainActor.run {
                    // Check if this is a user cancellation vs a real error
                    if error is CancellationError {
                        // User cancelled - don't show error, just stop processing
                        // The truncateResponse() method will handle cleanup
                        isProcessing = false
                    } else {
                        // Real error - show error message
                        // Check bounds in case messages were deleted during streaming
                        if assistantMessageIndex < messages.count {
                            messages[assistantMessageIndex].content = "Error: \(error.localizedDescription)"
                            messages[assistantMessageIndex].error = error.localizedDescription
                            errorMessage = error.localizedDescription
                        }
                        isProcessing = false
                    }
                }
            }
        }
    }

    // MARK: - Delete Message Pair

    func deleteMessagePair(messageId: UUID) {
        Task { @MainActor in
            // Find the message with the given ID inside the Task to avoid stale indices
            guard let messageIndex = messages.firstIndex(where: { $0.id == messageId }) else {
                return
            }

            if !isInDeletionConfirmationMode {
                // First call - enter confirmation mode
                isInDeletionConfirmationMode = true
                messagePairPendingDeletion = Set(findMessagePairIds(for: messageIndex))
            } else if messagePairPendingDeletion.contains(messageId) {
                // Second call on same pair - actually delete
                performDeletion(for: messageIndex)
            } else {
                // Different message pair clicked - switch to new pair
                messagePairPendingDeletion = Set(findMessagePairIds(for: messageIndex))
            }
        }
    }

    private func findMessagePairIds(for messageIndex: Int) -> [UUID] {
        var pairIds: [UUID] = []

        // Add bounds checking to prevent crashes
        guard messageIndex >= 0, messageIndex < messages.count else {
            return pairIds
        }

        if messageIndex % 2 == 0 { // Even index
            pairIds.append(messages[messageIndex].id)
            if messageIndex + 1 < messages.count {
                pairIds.append(messages[messageIndex + 1].id)
            }
        } else { // Odd index
            if messageIndex > 0 {
                pairIds.append(messages[messageIndex - 1].id)
            }
            pairIds.append(messages[messageIndex].id)
        }

        return pairIds
    }

    private func performDeletion(for messageIndex: Int) {
        // Add bounds checking to prevent crashes
        guard messageIndex >= 0, messageIndex < messages.count else {
            cancelDeletionConfirmation()
            return
        }

        // Use the same StopStreaming pattern as Command+N to handle both active streaming and pending requests
        NotificationCenter.default.post(name: NSNotification.Name("StopStreaming"), object: nil)

        // Delete based on index parity with additional bounds checking
        if messageIndex % 2 == 0 { // Even index
            // Make sure there's a message after this one to delete
            if messageIndex + 1 < messages.count {
                // Delete the next message first, then the current one
                messages.remove(at: messageIndex + 1)
                if messageIndex < messages.count { // Re-check bounds after first deletion
                    messages.remove(at: messageIndex)
                }
            } else {
                // Just delete the current message if there's no next one
                messages.remove(at: messageIndex)
            }
        } else { // Odd index
            // Make sure there's a message before this one to delete
            if messageIndex > 0, messageIndex < messages.count {
                // Delete the current message first, then the previous one
                messages.remove(at: messageIndex)
                let previousIndex = messageIndex - 1
                if previousIndex >= 0, previousIndex < messages.count { // Re-check bounds
                    messages.remove(at: previousIndex)
                }
            } else if messageIndex < messages.count {
                // Just delete the current message if there's no previous one
                messages.remove(at: messageIndex)
            }
        }

        // Clear confirmation state
        cancelDeletionConfirmation()
    }

    func cancelDeletionConfirmation() {
        Task { @MainActor in
            isInDeletionConfirmationMode = false
            messagePairPendingDeletion.removeAll()
        }
    }

    func deleteLastMessagePair() {
        guard let lastMessage = messages.last else { return }
        deleteMessagePair(messageId: lastMessage.id)
    }

    func exportChat() async {
        guard !messages.isEmpty else { return }

        do {
            let url = try await ChatExportService.shared.exportChat(
                messages: messages,
                modelName: selectedModelName
            )
            NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: url.path)
        } catch ChatExportError.exportCancelled {
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - NSImage Extensions for OpenAI API

extension NSImage {
    func base64EncodedString() -> String? {
        // Use the shared compression extension with default 0.7 compression factor
        return base64EncodedString(compressionFactor: 0.7)
    }

    func determineMimeType() -> String {
        // Use the shared MIME type method
        return jpegMimeType()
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
