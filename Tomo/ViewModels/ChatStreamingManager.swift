import Foundation
import SwiftOpenAI
import SwiftUI

extension NSImage {
    func base64EncodedString() -> String? {
        return base64EncodedString(compressionFactor: 0.7)
    }

    func determineMimeType() -> String {
        return jpegMimeType()
    }
}

extension ChatViewModel {
    func startStreamingResponse() async {
        guard openAIService.isConfigured else {
            isProcessing = true
            var assistantMessage = Message(role: .assistant, content: "OpenAI API is not configured. Please add your API key in Settings.", images: [], modelName: currentModel, personaId: PersonaManager.shared.selectedPersona?.id)
            assistantMessage.error = "API not configured"
            messages.append(assistantMessage)
            isProcessing = false
            return
        }

        let openAIMessages = convertToOpenAIMessages()

        isProcessing = true
        let assistantMessage = Message(role: .assistant, content: "", images: [], modelName: currentModel, personaId: PersonaManager.shared.selectedPersona?.id)
        messages.append(assistantMessage)
        let assistantMessageId = assistantMessage.id

        streamGeneration += 1
        let generation = streamGeneration

        streamingTask = Task {
            do {
                let stream = try await openAIService.streamChat(messages: openAIMessages)

                for try await chunkObject in stream {
                    try Task.checkCancellation()
                    if let content = chunkObject.choices?.first?.delta?.content {
                        await MainActor.run {
                            if generation != streamGeneration {
                                return
                            }
                            if let index = messages.firstIndex(where: { $0.id == assistantMessageId }) {
                                messages[index].content += content
                            }
                        }
                    }
                }

                await MainActor.run {
                    if generation == streamGeneration {
                        isProcessing = false
                    }
                }
            } catch {
                await MainActor.run {
                    if error is CancellationError {
                        isProcessing = false
                    } else {
                        if generation == streamGeneration,
                           let index = messages.firstIndex(where: { $0.id == assistantMessageId }) {
                            messages[index].content = "Error: \(error.localizedDescription)"
                            messages[index].error = error.localizedDescription
                            errorMessage = error.localizedDescription
                        }
                        isProcessing = false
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

        guard !messages.isEmpty,
              let lastMessage = messages.last,
              lastMessage.role == .assistant
        else {
            isProcessing = false
            return
        }

        if lastMessage.content.isEmpty {
            messages.removeLast()

            if !messages.isEmpty, messages.last?.role == .user {
                let userMessage = messages.removeLast()
                newMessageText = userMessage.content
                restoreAttachments(from: userMessage)
            }
        } else {
            messages[messages.count - 1].wasTruncated = true
        }

        isProcessing = false
    }

    func stopStreamingAndClear() async {
        if isProcessing {
            await truncateResponseAndWait()
        }
        clearMessages()
    }

    func xmlEscape(_ value: String) -> String {
        var escaped = value
        escaped = escaped.replacingOccurrences(of: "&", with: "&amp;")
        escaped = escaped.replacingOccurrences(of: "<", with: "&lt;")
        escaped = escaped.replacingOccurrences(of: ">", with: "&gt;")
        return escaped
    }

    func convertToOpenAIMessages() -> [ChatCompletionParameters.Message] {
        var openAIMessages: [ChatCompletionParameters.Message] = []

        let systemPrompt = PersonaManager.shared.currentSystemPrompt
        if !systemPrompt.isEmpty {
            openAIMessages.append(ChatCompletionParameters.Message(
                role: .system,
                content: .text(systemPrompt)
            ))
        }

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

            var messageContent = message.content

            if role == .user, !message.texts.isEmpty {
                if !messageContent.isEmpty {
                    messageContent += "\n\n"
                }

                for textItem in message.texts {
                    let sourceApp = xmlEscape(textItem.sourceApp)
                    let text = xmlEscape(textItem.text)
                    messageContent += "<captured_text><source_app>\(sourceApp)</source_app>"
                    messageContent += "<content>\(text)</content></captured_text>\n\n"
                }

                messageContent = messageContent.trimmingCharacters(in: .whitespacesAndNewlines)
            }

            if message.images.isEmpty {
                return ChatCompletionParameters.Message(
                    role: role,
                    content: .text(messageContent)
                )
            } else {
                var contentArray: [ChatCompletionParameters.Message.ContentType.MessageContent] = []

                if !messageContent.isEmpty {
                    contentArray.append(.text(messageContent))
                }

                for messageImage in message.images {
                    if let base64String = messageImage.image.base64EncodedString() {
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

    func regenerateResponse(forMessageId messageId: UUID) {
        guard let assistantIndex = messages.firstIndex(where: { $0.id == messageId && $0.role == .assistant }),
              assistantIndex > 0,
              messages[assistantIndex - 1].role == .user
        else {
            return
        }

        let oldTask = streamingTask
        streamingTask?.cancel()
        streamGeneration += 1

        Task { @MainActor in
            await oldTask?.value
            streamingTask = nil

            let messagesToKeep = messages[0 ..< assistantIndex]
            messages = Array(messagesToKeep)

            await startStreamingResponse()
        }
    }
}
