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

struct OpenAIMessageConverter: Sendable {
    func xmlEscape(_ value: String) -> String {
        guard value.contains("&") || value.contains("<") || value.contains(">") else {
            return value
        }

        var escaped = value
        escaped = escaped.replacingOccurrences(of: "&", with: "&amp;")
        escaped = escaped.replacingOccurrences(of: "<", with: "&lt;")
        escaped = escaped.replacingOccurrences(of: ">", with: "&gt;")
        return escaped
    }

    @MainActor
    func convertToOpenAIMessages(_ messages: [Message]) -> [ChatCompletionParameters.Message] {
        convertToOpenAIMessages(
            messages,
            systemPrompt: PersonaManager.shared.currentSystemPrompt
        )
    }

    func convertToOpenAIMessages(
        _ messages: [Message],
        systemPrompt: String
    ) -> [ChatCompletionParameters.Message] {
        var openAIMessages: [ChatCompletionParameters.Message] = []

        if !systemPrompt.isEmpty {
            openAIMessages.append(ChatCompletionParameters.Message(
                role: .system,
                content: .text(systemPrompt)
            ))
        }

        let convertedMessages = messages.compactMap { message -> ChatCompletionParameters.Message? in
            // A response stopped during thinking has no assistant answer to replay.
            if message.role == .assistant && message.content.isEmpty && !message.thinking.isEmpty {
                return nil
            }
            let role: ChatCompletionParameters.Message.Role

            switch message.role {
            case .user:
                role = .user
            case .assistant:
                role = .assistant
            case .system:
                role = .system
            }

            let messageContent: String
            if role == .user, !message.texts.isEmpty {
                let capturedTexts = message.texts.map { textItem in
                    let sourceApp = xmlEscape(textItem.sourceApp)
                    let text = xmlEscape(textItem.text)
                    return "<captured_text><source_app>\(sourceApp)</source_app>" +
                        "<content>\(text)</content></captured_text>"
                }

                messageContent = ([message.content] + capturedTexts)
                    .filter { !$0.isEmpty }
                    .joined(separator: "\n\n")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            } else {
                messageContent = message.content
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
                    let base64String = messageImage.imageData.base64EncodedString()
                    let mimeType = "image/jpeg"
                    if let imageUrl = URL(string: "data:\(mimeType);base64,\(base64String)") {
                        contentArray.append(.imageUrl(.init(url: imageUrl, detail: "low")))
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
}
