import Foundation
import SwiftOpenAI
import SwiftUI

struct ChatRequestOverrides {
    let service: OpenAIService
    let modelName: String
    let systemPrompt: String
    let personaID: UUID?
}

@MainActor
final class ChatStreamingController {
    private weak var viewModel: ChatViewModel?
    private let converter = OpenAIMessageConverter()

    var streamingTask: Task<Void, Never>?
    var streamGeneration: Int = 0

    private static let flushInterval: TimeInterval = 0.05

    init(viewModel: ChatViewModel) {
        self.viewModel = viewModel
    }

    func xmlEscape(_ value: String) -> String {
        converter.xmlEscape(value)
    }

    func convertToOpenAIMessages() -> [ChatCompletionParameters.Message] {
        guard let viewModel = viewModel else { return [] }
        return converter.convertToOpenAIMessages(viewModel.messages)
    }

    func startStreamingResponse(overrides: ChatRequestOverrides? = nil) async {
        guard let viewModel = viewModel else { return }

        let service = overrides?.service ?? viewModel.openAIService
        // Retry credential loading after startup/Keychain failures and use the current selection.
        if overrides == nil {
            service.reload()
        }
        let modelName = overrides?.modelName ?? viewModel.currentModel
        let personaID = overrides == nil
            ? PersonaManager.shared.selectedPersona?.id
            : overrides?.personaID

        guard service.isConfigured else {
            viewModel.isProcessing = true
            let message = service.configurationErrorMessage ?? OpenAIServiceError.notConfigured.localizedDescription
            var assistantMessage = Message(role: .assistant, content: message, images: [], modelName: modelName, personaId: personaID)
            assistantMessage.error = "API not configured"
            viewModel.messages.append(assistantMessage)
            viewModel.isProcessing = false
            return
        }

        let messagesSnapshot = viewModel.messages
        let systemPrompt = overrides?.systemPrompt ?? PersonaManager.shared.currentSystemPrompt
        let converter = converter
        viewModel.isProcessing = true
        let assistantMessage = Message(role: .assistant, content: "", images: [], modelName: modelName, personaId: personaID)
        viewModel.messages.append(assistantMessage)
        let assistantMessageId = assistantMessage.id
        let cachedIndex = viewModel.messages.count - 1

        streamGeneration += 1
        let generation = streamGeneration

        streamingTask = Task {
            var buffer = ""
            var thinkingBuffer = ""
            var isThinking = false
            var lastFlush = Date()

            @MainActor func resolveIndex() -> Int? {
                guard let viewModel = self.viewModel else { return nil }
                if cachedIndex < viewModel.messages.count,
                   viewModel.messages[cachedIndex].id == assistantMessageId {
                    return cachedIndex
                }
                return viewModel.messages.firstIndex(where: { $0.id == assistantMessageId })
            }

            func flush() async {
                let pending = buffer
                let pendingThinking = thinkingBuffer
                buffer = ""
                thinkingBuffer = ""
                guard !pending.isEmpty || !pendingThinking.isEmpty else { return }
                await MainActor.run {
                    guard generation == self.streamGeneration,
                          let viewModel = self.viewModel,
                          let index = resolveIndex()
                    else { return }
                    viewModel.messages[index].content += pending
                    viewModel.messages[index].thinking += pendingThinking
                    viewModel.messages[index].isThinking = isThinking
                }
            }

            do {
                let openAIMessages = await Task.detached(priority: .userInitiated) {
                    converter.convertToOpenAIMessages(
                        messagesSnapshot,
                        systemPrompt: systemPrompt
                    )
                }.value
                try Task.checkCancellation()

                let stream = try await service.streamChat(messages: openAIMessages)

                for try await chunkObject in stream {
                    try Task.checkCancellation()
                    if generation != self.streamGeneration {
                        break
                    }
                    let delta = chunkObject.choices?.first?.delta
                    let wasThinking = isThinking
                    if let thinking = delta?.reasoningContent, !thinking.isEmpty {
                        thinkingBuffer += thinking
                        isThinking = true
                    }
                    if let content = delta?.content, !content.isEmpty {
                        buffer += content
                        isThinking = false
                    }
                    let now = Date()
                    if wasThinking != isThinking || now.timeIntervalSince(lastFlush) >= Self.flushInterval {
                        await flush()
                        lastFlush = now
                    }
                }

                await flush()

                await MainActor.run {
                    if generation == self.streamGeneration {
                        if let index = resolveIndex() {
                            self.viewModel?.messages[index].isThinking = false
                        }
                        self.viewModel?.isProcessing = false
                    }
                }
            } catch {
                await flush()

                await MainActor.run {
                    guard let viewModel = self.viewModel else { return }
                    guard generation == self.streamGeneration else { return }
                    if let index = resolveIndex() {
                        viewModel.messages[index].isThinking = false
                    }
                    if error is CancellationError {
                        viewModel.isProcessing = false
                    } else {
                        if generation == self.streamGeneration,
                           let index = resolveIndex() {
                            viewModel.messages[index].content = "Error: \(error.localizedDescription)"
                            viewModel.messages[index].error = error.localizedDescription
                            viewModel.errorMessage = error.localizedDescription
                        }
                        viewModel.isProcessing = false
                    }
                }
            }
        }
    }

    func truncateResponse() {
        Task { @MainActor in
            await truncateResponseAndWait()
        }
    }

    func truncateResponseAndWait() async {
        let oldTask = streamingTask
        streamingTask?.cancel()
        streamGeneration += 1

        await oldTask?.value
        streamingTask = nil

        guard let viewModel = viewModel else { return }

        guard !viewModel.messages.isEmpty,
              let lastMessage = viewModel.messages.last,
              lastMessage.role == .assistant
        else {
            viewModel.isProcessing = false
            return
        }

        viewModel.messages[viewModel.messages.count - 1].isThinking = false
        if lastMessage.content.isEmpty && lastMessage.thinking.isEmpty {
            viewModel.messages.removeLast()

            if !viewModel.messages.isEmpty, viewModel.messages.last?.role == .user {
                let userMessage = viewModel.messages.removeLast()
                viewModel.newMessageText = userMessage.content
                viewModel.restoreAttachments(from: userMessage)
            }
        } else {
            viewModel.messages[viewModel.messages.count - 1].wasTruncated = true
        }

        viewModel.isProcessing = false
    }

    func stopStreamingAndClear() async {
        guard let viewModel = viewModel else { return }
        if viewModel.isProcessing {
            await truncateResponseAndWait()
        }
        viewModel.clearMessages()
    }

    func regenerateResponse(forMessageId messageId: UUID) {
        guard let viewModel = viewModel,
              let assistantIndex = viewModel.messages.firstIndex(where: { $0.id == messageId && $0.role == .assistant }),
              assistantIndex > 0,
              viewModel.messages[assistantIndex - 1].role == .user
        else {
            return
        }

        let oldTask = streamingTask
        streamingTask?.cancel()
        streamGeneration += 1

        Task { @MainActor in
            await oldTask?.value
            streamingTask = nil

            guard let viewModel = self.viewModel else { return }
            let messagesToKeep = viewModel.messages[0 ..< assistantIndex]
            viewModel.messages = Array(messagesToKeep)

            await startStreamingResponse()
        }
    }
}
