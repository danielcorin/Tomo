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

@MainActor
struct OpenAIMessageConverter {
    func xmlEscape(_ value: String) -> String {
        var escaped = value
        escaped = escaped.replacingOccurrences(of: "&", with: "&amp;")
        escaped = escaped.replacingOccurrences(of: "<", with: "&lt;")
        escaped = escaped.replacingOccurrences(of: ">", with: "&gt;")
        return escaped
    }

    func convertToOpenAIMessages(_ messages: [Message]) -> [ChatCompletionParameters.Message] {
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
}
