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

    func clearAttachments() {
        selectedImages.removeAll()
        selectedImageTimestamps.removeAll()
        selectedSourceApps.removeAll()
        selectedBundleIdentifiers.removeAll()
        selectedTexts.removeAll()
    }

    func getCombinedPreviewElements() -> [PreviewElement] {
        var elements: [PreviewElement] = []

        for (index, _) in selectedImages.enumerated() {
            let timestamp = index < selectedImageTimestamps.count ?
                selectedImageTimestamps[index] :
                Date().addingTimeInterval(-Double(selectedImages.count - index))

            elements.append(PreviewElement(
                type: .image,
                index: index,
                timestamp: timestamp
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
        selectedImages = userMessage.images.map { $0.image }
        selectedImageTimestamps = userMessage.images.map { $0.timestamp }
        selectedSourceApps = userMessage.images.map { $0.sourceApp }
        selectedBundleIdentifiers = userMessage.images.map { $0.bundleIdentifier }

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
        zip(zip(zip(selectedImages, selectedImageTimestamps), selectedSourceApps), selectedBundleIdentifiers).map { data, bundleIdentifier in
            let ((image, timestamp), sourceApp) = data
            return MessageImage(image: image, sourceApp: sourceApp, bundleIdentifier: bundleIdentifier, timestamp: timestamp)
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
