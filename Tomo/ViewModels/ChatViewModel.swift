import Combine
import Foundation
import SwiftOpenAI
import SwiftUI

@MainActor
class ChatViewModel: ObservableObject {
    @Published var messages: [Message] = []
    @Published var newMessageText: String = ""
    @Published var isProcessing = false
    @Published var selectedImageAttachments: [ImageAttachment] = []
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

    let openAIService: OpenAIService

    /// Identifies the visible conversation in history; clearing the chat starts a new one.
    private(set) var conversationID = UUID()
    private let historyRecorder: ConversationHistoryRecorder?
    private var historyCancellable: AnyCancellable?
    static let historySaveDelay: DispatchQueue.SchedulerTimeType.Stride = .milliseconds(300)

    private(set) lazy var streaming = ChatStreamingController(viewModel: self)
    private(set) lazy var attachments = MessageAttachmentManager(viewModel: self)

    init(openAIService: OpenAIService? = nil, historyRecorder: ConversationHistoryRecorder? = nil) {
        self.openAIService = openAIService ?? OpenAIService.shared()
        self.historyRecorder = historyRecorder
        if historyRecorder != nil {
            // Save once the conversation settles, not for every streamed token.
            historyCancellable = Publishers.CombineLatest($messages, $isProcessing)
                .debounce(for: Self.historySaveDelay, scheduler: DispatchQueue.main)
                .sink { [weak self] messages, isProcessing in
                    guard let self, !isProcessing else { return }
                    self.historyRecorder?.record(conversationID: self.conversationID, messages: messages)
                }
        }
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

    func sendMessage(overrides: ChatRequestOverrides? = nil) {
        guard commitPendingUserMessage() != nil else { return }

        Task {
            await streaming.startStreamingResponse(overrides: overrides)
        }
    }

    func sendExternalMessage(
        text: String,
        images: [(image: NSImage, fileName: String)],
        overrides: ChatRequestOverrides
    ) {
        guard commitExternalUserMessage(text: text, images: images) != nil else { return }

        Task {
            await streaming.startStreamingResponse(overrides: overrides)
        }
    }

    @discardableResult
    func commitExternalUserMessage(
        text: String,
        images: [(image: NSImage, fileName: String)]
    ) -> Message? {
        guard ChatInputTextMetrics.hasSendableContent(text, hasAttachments: !images.isEmpty) else {
            return nil
        }

        cancelDeletionConfirmation()
        let timestamp = Date()
        let userMessage = Message(
            role: .user,
            content: text,
            timestamp: timestamp,
            wasTruncated: false,
            messageImages: images.map {
                MessageImage(
                    image: $0.image,
                    sourceApp: $0.fileName,
                    bundleIdentifier: nil,
                    timestamp: timestamp
                )
            }
        )
        messages.append(userMessage)
        return userMessage
    }

    @discardableResult
    func commitPendingUserMessage() -> Message? {
        guard ChatInputTextMetrics.hasSendableContent(
            newMessageText,
            hasAttachments: !selectedImageAttachments.isEmpty || !selectedTexts.isEmpty
        ) else {
            return nil
        }

        cancelDeletionConfirmation()

        let userMessage = Message(
            role: .user,
            content: newMessageText,
            timestamp: Date(),
            wasTruncated: false,
            messageImages: attachments.buildMessageImages(),
            texts: attachments.buildMessageTexts()
        )

        messages.append(userMessage)
        newMessageText = ""
        clearAttachments()
        return userMessage
    }

    func clearMessages() {
        if messages.isEmpty {
            newMessageText = ""
            clearAttachments()
        } else {
            // Save the ending conversation now; a pending debounced save would see it already cleared.
            historyRecorder?.record(
                conversationID: conversationID,
                messages: messages,
                streamWasInterrupted: isProcessing
            )
            conversationID = UUID()
            messages = []
        }
    }

    /// Saves the visible conversation immediately, for app termination and history reads.
    func saveHistoryNow() {
        guard !messages.isEmpty else { return }
        historyRecorder?.record(
            conversationID: conversationID,
            messages: messages,
            streamWasInterrupted: isProcessing,
            synchronously: true
        )
    }

    func startStreamingResponse() async {
        await streaming.startStreamingResponse()
    }

    func truncateResponse() {
        streaming.truncateResponse()
    }

    func truncateResponseAndWait() async {
        await streaming.truncateResponseAndWait()
    }

    func stopStreamingAndClear() async {
        await streaming.stopStreamingAndClear()
    }

    func regenerateResponse(forMessageId messageId: UUID) {
        streaming.regenerateResponse(forMessageId: messageId)
    }

    func xmlEscape(_ value: String) -> String {
        streaming.xmlEscape(value)
    }

    func convertToOpenAIMessages() -> [ChatCompletionParameters.Message] {
        streaming.convertToOpenAIMessages()
    }

    func addImage(
        _ image: NSImage,
        sourceApp: String = NSWorkspace.shared.frontmostApplication?.localizedName ?? "Unknown App",
        bundleIdentifier: String? = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
    ) {
        attachments.addImage(image, sourceApp: sourceApp, bundleIdentifier: bundleIdentifier)
    }

    func addImage(_ image: NSImage, fileName: String) {
        attachments.addImage(image, fileName: fileName)
    }

    func removeImage(id: UUID) {
        attachments.removeImage(id: id)
    }

    func addCapturedText(_ capturedText: CapturedText) {
        attachments.addCapturedText(capturedText)
    }

    func removeCapturedText(id: UUID) {
        attachments.removeCapturedText(id: id)
    }

    func clearAttachments() {
        attachments.clearAttachments()
    }

    func getCombinedPreviewElements() -> [PreviewElement] {
        attachments.getCombinedPreviewElements()
    }

    func restoreAttachments(from userMessage: Message) {
        attachments.restoreAttachments(from: userMessage)
    }

    func buildMessageImages() -> [MessageImage] {
        attachments.buildMessageImages()
    }

    func buildMessageTexts() -> [MessageText] {
        attachments.buildMessageTexts()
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

        // Stop only this conversation's stream; posting .stopStreaming would truncate every view model's.
        handleStopStreaming()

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
        isInDeletionConfirmationMode = false
        messagePairPendingDeletion.removeAll()
    }

    func deleteLastMessagePair() {
        guard let lastMessage = messages.last else { return }
        deleteMessagePair(messageId: lastMessage.id)
    }

    func deleteLastMessagePairImmediately() {
        guard !messages.isEmpty else { return }
        performDeletion(for: messages.count - 1)
    }

    @discardableResult
    func deleteMessagePairImmediately(messageId: UUID) -> Bool {
        guard let index = messages.firstIndex(where: { $0.id == messageId }) else {
            return false
        }
        performDeletion(for: index)
        return true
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
