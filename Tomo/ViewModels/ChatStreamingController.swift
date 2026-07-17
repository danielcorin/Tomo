import Foundation
import SwiftOpenAI
import SwiftUI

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

    func startStreamingResponse() async {
        guard let viewModel = viewModel else { return }

        guard viewModel.openAIService.isConfigured else {
            viewModel.isProcessing = true
            var assistantMessage = Message(role: .assistant, content: "OpenAI API is not configured. Please add your API key in Settings.", images: [], modelName: viewModel.currentModel, personaId: PersonaManager.shared.selectedPersona?.id)
            assistantMessage.error = "API not configured"
            viewModel.messages.append(assistantMessage)
            viewModel.isProcessing = false
            return
        }

        let messagesSnapshot = viewModel.messages
        let systemPrompt = PersonaManager.shared.currentSystemPrompt
        let converter = converter
        viewModel.isProcessing = true
        let assistantMessage = Message(role: .assistant, content: "", images: [], modelName: viewModel.currentModel, personaId: PersonaManager.shared.selectedPersona?.id)
        viewModel.messages.append(assistantMessage)
        let assistantMessageId = assistantMessage.id
        let cachedIndex = viewModel.messages.count - 1

        streamGeneration += 1
        let generation = streamGeneration

        streamingTask = Task {
            var buffer = ""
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
                buffer = ""
                guard !pending.isEmpty else { return }
                await MainActor.run {
                    guard generation == self.streamGeneration,
                          let viewModel = self.viewModel,
                          let index = resolveIndex()
                    else { return }
                    viewModel.messages[index].content += pending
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

                let stream = try await viewModel.openAIService.streamChat(messages: openAIMessages)

                for try await chunkObject in stream {
                    try Task.checkCancellation()
                    if generation != self.streamGeneration {
                        break
                    }
                    if let content = chunkObject.choices?.first?.delta?.content {
                        buffer += content
                        let now = Date()
                        if now.timeIntervalSince(lastFlush) >= Self.flushInterval {
                            await flush()
                            lastFlush = now
                        }
                    }
                }

                await flush()

                await MainActor.run {
                    if generation == self.streamGeneration {
                        self.viewModel?.isProcessing = false
                    }
                }
            } catch {
                await flush()

                await MainActor.run {
                    guard let viewModel = self.viewModel else { return }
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

        if lastMessage.content.isEmpty {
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
