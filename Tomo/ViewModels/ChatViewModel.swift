import Foundation
import SwiftOpenAI
import SwiftUI

@MainActor
class ChatViewModel: ObservableObject {
    @Published var messages: [Message] = []
    @Published var newMessageText: String = ""
    @Published var isProcessing = false
    @Published var selectedImages: [NSImage] = []
    @Published var selectedImageTimestamps: [Date] = []
    @Published var selectedSourceApps: [String] = []
    @Published var selectedBundleIdentifiers: [String?] = []
    @Published var selectedTexts: [CapturedText] = []
    @Published var errorMessage: String? = nil

    @Published var isInDeletionConfirmationMode = false
    @Published var messagePairPendingDeletion: Set<UUID> = []

    var currentModel: String {
        return openAIService.model
    }

    var selectedModelName: String {
        return openAIService.model
    }

    var streamingTask: Task<Void, Never>?
    var streamGeneration: Int = 0

    let openAIService = OpenAIService.shared()

    init() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleStopStreaming),
            name: .stopStreaming,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleOpenAIServiceReloaded),
            name: .openAIServiceReloaded,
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
        objectWillChange.send()
    }

    func sendMessage() {
        guard !newMessageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !selectedImages.isEmpty || !selectedTexts.isEmpty else {
            return
        }

        cancelDeletionConfirmation()

        let messageText = newMessageText

        Task { @MainActor in
            let messageImages = buildMessageImages()
            let messageTexts = buildMessageTexts()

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
            clearAttachments()

            await startStreamingResponse()
        }
    }

    func clearMessages() {
        if messages.isEmpty {
            newMessageText = ""
            clearAttachments()
        } else {
            messages = []
        }
    }

    func deleteMessagePair(messageId: UUID) {
        Task { @MainActor in
            guard let messageIndex = messages.firstIndex(where: { $0.id == messageId }) else {
                return
            }

            if !isInDeletionConfirmationMode {
                isInDeletionConfirmationMode = true
                messagePairPendingDeletion = Set(findMessagePairIds(for: messageIndex))
            } else if messagePairPendingDeletion.contains(messageId) {
                performDeletion(for: messageIndex)
            } else {
                messagePairPendingDeletion = Set(findMessagePairIds(for: messageIndex))
            }
        }
    }

    private func findMessagePairIds(for messageIndex: Int) -> [UUID] {
        var pairIds: [UUID] = []

        guard messageIndex >= 0, messageIndex < messages.count else {
            return pairIds
        }

        if messageIndex % 2 == 0 {
            pairIds.append(messages[messageIndex].id)
            if messageIndex + 1 < messages.count {
                pairIds.append(messages[messageIndex + 1].id)
            }
        } else {
            if messageIndex > 0 {
                pairIds.append(messages[messageIndex - 1].id)
            }
            pairIds.append(messages[messageIndex].id)
        }

        return pairIds
    }

    private func performDeletion(for messageIndex: Int) {
        guard messageIndex >= 0, messageIndex < messages.count else {
            cancelDeletionConfirmation()
            return
        }

        NotificationCenter.default.post(name: .stopStreaming, object: nil)

        if messageIndex % 2 == 0 {
            if messageIndex + 1 < messages.count {
                messages.remove(at: messageIndex + 1)
                if messageIndex < messages.count {
                    messages.remove(at: messageIndex)
                }
            } else {
                messages.remove(at: messageIndex)
            }
        } else {
            if messageIndex > 0, messageIndex < messages.count {
                messages.remove(at: messageIndex)
                let previousIndex = messageIndex - 1
                if previousIndex >= 0, previousIndex < messages.count {
                    messages.remove(at: previousIndex)
                }
            } else if messageIndex < messages.count {
                messages.remove(at: messageIndex)
            }
        }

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
