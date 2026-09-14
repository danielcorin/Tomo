import AppKit
import Foundation

enum ChatExportError: LocalizedError {
    case noMessages
    case exportCancelled
    case failedToCreateDirectory
    case failedToWriteFile(String)
    case failedToExportImage(Int)

    var errorDescription: String? {
        switch self {
        case .noMessages:
            return "No messages to export"
        case .exportCancelled:
            return "Export cancelled"
        case .failedToCreateDirectory:
            return "Failed to create export directory"
        case .failedToWriteFile(let filename):
            return "Failed to write file: \(filename)"
        case .failedToExportImage(let index):
            return "Failed to export image \(index)"
        }
    }
}

@MainActor
class ChatExportService {
    static let shared = ChatExportService()

    private let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        return formatter
    }()

    private let headerDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .long
        formatter.timeStyle = .short
        return formatter
    }()

    private let messageTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.timeStyle = .medium
        return formatter
    }()

    private init() {}

    func exportChat(messages: [Message], modelName: String) async throws -> URL {
        guard !messages.isEmpty else {
            throw ChatExportError.noMessages
        }

        let panel = NSSavePanel()
        panel.title = "Export Chat"
        panel.nameFieldLabel = "Export folder name:"
        panel.nameFieldStringValue = "chat-\(dateFormatter.string(from: Date()))"
        panel.canCreateDirectories = true
        panel.showsTagField = false

        let response: NSApplication.ModalResponse
        if let window = NSApp.keyWindow ?? NSApp.windows.first {
            response = await panel.beginSheetModal(for: window)
        } else {
            response = await withCheckedContinuation { continuation in
                panel.begin { continuation.resume(returning: $0) }
            }
        }

        guard response == .OK, let baseURL = panel.url else {
            throw ChatExportError.exportCancelled
        }

        return try await performExport(messages: messages, modelName: modelName, to: baseURL)
    }

    func exportChat(messages: [Message], modelName: String, to baseURL: URL) async throws -> URL {
        guard !messages.isEmpty else {
            throw ChatExportError.noMessages
        }
        return try await performExport(messages: messages, modelName: modelName, to: baseURL)
    }

    func stageChatExport(messages: [Message], modelName: String) async throws -> URL {
        guard !messages.isEmpty else {
            throw ChatExportError.noMessages
        }

        let fileManager = FileManager.default
        let stagingRoot = TomoCompanionPaths.chatExportStagingDirectory
        do {
            try fileManager.createDirectory(
                at: stagingRoot,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
        } catch {
            throw ChatExportError.failedToCreateDirectory
        }

        removeExpiredStagedExports(in: stagingRoot)
        let destination = stagingRoot.appendingPathComponent(
            UUID().uuidString,
            isDirectory: true
        )
        return try await performExport(
            messages: messages,
            modelName: modelName,
            to: destination
        )
    }

    private func performExport(messages: [Message], modelName: String, to baseURL: URL) async throws -> URL {
        let fileManager = FileManager.default

        do {
            try fileManager.createDirectory(at: baseURL, withIntermediateDirectories: true)
        } catch {
            throw ChatExportError.failedToCreateDirectory
        }

        var imageIndex = 0
        var imageReferences: [UUID: [(index: Int, filename: String)]] = [:]
        let hasImages = messages.contains { !$0.images.isEmpty }

        if hasImages {
            let imagesURL = baseURL.appendingPathComponent("images")
            try fileManager.createDirectory(at: imagesURL, withIntermediateDirectories: true)

            for message in messages {
                var messageImageRefs: [(index: Int, filename: String)] = []

                for messageImage in message.images {
                    imageIndex += 1
                    let roleSuffix = message.role == .user ? "user" : "assistant"
                    let filename = String(format: "%03d-%@.png", imageIndex, roleSuffix)
                    let imageURL = imagesURL.appendingPathComponent(filename)

                    guard let tiffData = messageImage.image.tiffRepresentation,
                          let bitmap = NSBitmapImageRep(data: tiffData),
                          let pngData = bitmap.representation(using: .png, properties: [:])
                    else {
                        throw ChatExportError.failedToExportImage(imageIndex)
                    }

                    try pngData.write(to: imageURL)
                    messageImageRefs.append((index: imageIndex, filename: filename))
                }

                if !messageImageRefs.isEmpty {
                    imageReferences[message.id] = messageImageRefs
                }
            }
        }

        let markdown = generateMarkdown(
            messages: messages,
            modelName: modelName,
            imageReferences: imageReferences
        )

        let markdownURL = baseURL.appendingPathComponent("conversation.md")
        do {
            try markdown.write(to: markdownURL, atomically: true, encoding: .utf8)
        } catch {
            throw ChatExportError.failedToWriteFile("conversation.md")
        }

        return baseURL
    }

    private func generateMarkdown(
        messages: [Message],
        modelName: String,
        imageReferences: [UUID: [(index: Int, filename: String)]]
    ) -> String {
        var lines: [String] = []

        lines.append("# Chat Export")
        lines.append("")
        lines.append("**Exported:** \(headerDateFormatter.string(from: Date()))")
        lines.append("**Model:** \(modelName)")

        if let firstMessageWithPersona = messages.first(where: { $0.personaId != nil }),
           let personaId = firstMessageWithPersona.personaId,
           let persona = PersonaManager.shared.personas.first(where: { $0.id == personaId })
        {
            lines.append("**Persona:** \(persona.name)")
        }

        lines.append("")
        lines.append("---")

        for message in messages {
            guard message.role != .system else { continue }

            lines.append("")

            let roleTitle = message.role == .user ? "User" : "Assistant"
            lines.append("### \(roleTitle)")
            lines.append("*\(messageTimeFormatter.string(from: message.timestamp))*")

            if let refs = imageReferences[message.id] {
                lines.append("")
                for ref in refs {
                    lines.append("![Image](images/\(ref.filename))")
                }
            }

            if !message.texts.isEmpty {
                lines.append("")
                for textItem in message.texts {
                    lines.append("**Captured from \(textItem.sourceApp):**")
                    lines.append("```")
                    lines.append(textItem.text)
                    lines.append("```")
                    lines.append("")
                }
            }

            if !message.content.isEmpty {
                lines.append("")
                lines.append(message.content)
            }

            if message.wasTruncated {
                lines.append("")
                lines.append("*(truncated)*")
            }

            if let error = message.error {
                lines.append("")
                lines.append("⚠️ **Error:** \(error)")
            }

            lines.append("")
            lines.append("---")
        }

        return lines.joined(separator: "\n")
    }

    private func removeExpiredStagedExports(in directory: URL) {
        let fileManager = FileManager.default
        guard let urls = try? fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return
        }

        let expirationDate = Date().addingTimeInterval(-24 * 60 * 60)
        for url in urls {
            let modified = try? url.resourceValues(
                forKeys: [.contentModificationDateKey]
            ).contentModificationDate
            if let modified, modified < expirationDate {
                try? fileManager.removeItem(at: url)
            }
        }
    }
}
