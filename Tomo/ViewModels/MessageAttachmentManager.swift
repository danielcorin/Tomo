import Foundation
import SwiftUI

@MainActor
final class MessageAttachmentManager {
    private unowned let viewModel: ChatViewModel

    init(viewModel: ChatViewModel) {
        self.viewModel = viewModel
    }

    func addImage(
        _ image: NSImage,
        sourceApp: String = NSWorkspace.shared.frontmostApplication?.localizedName ?? "Unknown App",
        bundleIdentifier: String? = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
    ) {
        viewModel.selectedImageAttachments.append(
            ImageAttachment(
                image: image,
                sourceApp: sourceApp,
                bundleIdentifier: bundleIdentifier,
                timestamp: Date()
            )
        )
    }

    /// Adds an image that came from a file rather than a running application,
    /// so previews show the file name instead of claiming the frontmost app
    /// (which would be Tomo itself when using the file picker).
    func addImage(_ image: NSImage, fileName: String) {
        viewModel.selectedImageAttachments.append(
            ImageAttachment(
                image: image,
                sourceApp: fileName,
                bundleIdentifier: nil,
                timestamp: Date()
            )
        )
    }

    func removeImage(id: UUID) {
        viewModel.selectedImageAttachments.removeAll { $0.id == id }
    }

    func addCapturedText(_ capturedText: CapturedText) {
        viewModel.selectedTexts.append(capturedText)
    }

    func removeCapturedText(id: UUID) {
        viewModel.selectedTexts.removeAll { $0.id == id }
    }

    func clearAttachments() {
        viewModel.selectedImageAttachments.removeAll()
        viewModel.selectedTexts.removeAll()
    }

    func getCombinedPreviewElements() -> [PreviewElement] {
        var elements: [PreviewElement] = []

        for (index, attachment) in viewModel.selectedImageAttachments.enumerated() {
            elements.append(PreviewElement(
                id: "img_\(attachment.id.uuidString)",
                type: .image,
                index: index,
                timestamp: attachment.timestamp
            ))
        }

        for (index, text) in viewModel.selectedTexts.enumerated() {
            elements.append(PreviewElement(
                id: "txt_\(text.id.uuidString)",
                type: .text,
                index: index,
                timestamp: text.timestamp
            ))
        }

        return elements.sorted { $0.timestamp > $1.timestamp }
    }

    func restoreAttachments(from userMessage: Message) {
        viewModel.selectedImageAttachments = userMessage.images.map { messageImage in
            ImageAttachment(
                imageData: messageImage.imageData,
                sourceApp: messageImage.sourceApp,
                bundleIdentifier: messageImage.bundleIdentifier,
                timestamp: messageImage.timestamp
            )
        }

        viewModel.selectedTexts = userMessage.texts.map { messageText in
            CapturedText(
                text: messageText.text,
                sourceApp: messageText.sourceApp,
                bundleIdentifier: messageText.bundleIdentifier,
                timestamp: messageText.timestamp
            )
        }
    }

    func buildMessageImages() -> [MessageImage] {
        viewModel.selectedImageAttachments.map { attachment in
            MessageImage(
                imageData: attachment.imageData,
                sourceApp: attachment.sourceApp,
                bundleIdentifier: attachment.bundleIdentifier,
                timestamp: attachment.timestamp
            )
        }
    }

    func buildMessageTexts() -> [MessageText] {
        viewModel.selectedTexts.map { capturedText in
            MessageText(
                text: capturedText.text,
                sourceApp: capturedText.sourceApp,
                bundleIdentifier: capturedText.bundleIdentifier,
                timestamp: capturedText.timestamp
            )
        }
    }
}
