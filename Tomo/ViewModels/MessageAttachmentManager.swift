import Foundation
import SwiftUI

struct ImageWithTimestamp {
    let image: NSImage
    let timestamp: Date
}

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
    func addImage(
        _ image: NSImage,
        sourceApp: String = NSWorkspace.shared.frontmostApplication?.localizedName ?? "Unknown App"
    ) {
        let bundleIdentifier = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        selectedImageAttachments.append(
            ImageAttachment(
                image: image,
                sourceApp: sourceApp,
                bundleIdentifier: bundleIdentifier,
                timestamp: Date()
            )
        )
    }

    func removeImage(at index: Int) {
        guard index < selectedImageAttachments.count else { return }
        selectedImageAttachments.remove(at: index)
    }

    func addCapturedText(_ capturedText: CapturedText) {
        selectedTexts.append(capturedText)
    }

    func removeCapturedText(at index: Int) {
        guard index < selectedTexts.count else { return }
        selectedTexts.remove(at: index)
    }

    func clearAttachments() {
        selectedImageAttachments.removeAll()
        selectedTexts.removeAll()
    }

    func getCombinedPreviewElements() -> [PreviewElement] {
        var elements: [PreviewElement] = []

        for (index, attachment) in selectedImageAttachments.enumerated() {
            elements.append(PreviewElement(
                type: .image,
                index: index,
                timestamp: attachment.timestamp
            ))
        }

        for (index, text) in selectedTexts.enumerated() {
            elements.append(PreviewElement(
                type: .text,
                index: index,
                timestamp: text.timestamp
            ))
        }

        return elements.sorted { $0.timestamp > $1.timestamp }
    }

    func restoreAttachments(from userMessage: Message) {
        selectedImageAttachments = userMessage.images.map { messageImage in
            ImageAttachment(
                image: messageImage.image,
                sourceApp: messageImage.sourceApp,
                bundleIdentifier: messageImage.bundleIdentifier,
                timestamp: messageImage.timestamp
            )
        }

        selectedTexts = userMessage.texts.map { messageText in
            CapturedText(
                text: messageText.text,
                sourceApp: messageText.sourceApp,
                bundleIdentifier: messageText.bundleIdentifier,
                timestamp: messageText.timestamp
            )
        }
    }

    func buildMessageImages() -> [MessageImage] {
        selectedImageAttachments.map { attachment in
            MessageImage(
                image: attachment.image,
                sourceApp: attachment.sourceApp,
                bundleIdentifier: attachment.bundleIdentifier,
                timestamp: attachment.timestamp
            )
        }
    }

    func buildMessageTexts() -> [MessageText] {
        selectedTexts.map { capturedText in
            MessageText(
                text: capturedText.text,
                sourceApp: capturedText.sourceApp,
                bundleIdentifier: capturedText.bundleIdentifier,
                timestamp: capturedText.timestamp
            )
        }
    }
}
