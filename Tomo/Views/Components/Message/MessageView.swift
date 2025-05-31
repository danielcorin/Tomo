//
//  MessageView.swift
//  Tomo
//
//  Created by AI on 4/15/25.
//

import SwiftUI
import MarkdownUI

struct MessageView: View {
    let message: Message
    @EnvironmentObject private var chatViewModel: ChatViewModel
    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered = false
    @State private var showCopied = false
    @State private var isCopyButtonHovered = false
    @State private var isReloadButtonHovered = false
    @State private var isTrashButtonHovered = false
    @State private var isMarkdownToggleHovered = false
    @State private var showRawMarkdown = false
    // Memoization for attachment elements to prevent recalculation
    @State private var cachedAttachments: [AttachmentElement]? = nil

    // Computed property for deep nesting detection - checks immediately and updates automatically
    private var hasDeepNesting: Bool {
        detectDeeplyNestedLists(in: message.content)
    }

    var body: some View {
        messageContent
            .background(messageBackground)
            .overlay(errorOverlay)
            .cornerRadius(DesignSystem.Radius.medium.rawValue)
            // Using a modifier to detect hover that doesn't trigger a full redraw of the content
            .onHover { hovering in
                if hovering != isHovered {
                    withAnimation(.easeInOut(duration: DesignSystem.Duration.fast.rawValue)) {
                        isHovered = hovering
                    }
                }
            }
            .onAppear {
                // Initialize cached attachments once
                if cachedAttachments == nil {
                    cachedAttachments = calculateSortedAttachments()
                }
            }
    }

    // MARK: - Deep Nesting Detection

    private func detectDeeplyNestedLists(in content: String) -> Bool {
        let lines = content.components(separatedBy: .newlines)
        let maxAllowedDepth = 5 // More aggressive threshold for performance
        var maxDepth = 0
        var consecutiveIndentedLines = 0
        var lastIndentLevel = 0

        for line in lines {
            let trimmedLine = line.trimmingCharacters(in: .whitespaces)

            // Skip empty lines
            if trimmedLine.isEmpty {
                continue
            }

            // Check if this is a list item
            let isListItem = trimmedLine.hasPrefix("- ") || trimmedLine.hasPrefix("* ") ||
                           trimmedLine.hasPrefix("+ ") || isNumberedListItem(trimmedLine)

            if isListItem {
                // Count leading spaces to determine nesting depth
                let leadingSpaces = line.prefix(while: { $0 == " " }).count
                let currentIndentLevel = leadingSpaces / 2 + 1 // Assuming 2 spaces per indent level

                maxDepth = max(maxDepth, currentIndentLevel)

                // Early detection: if we see consecutive lines with increasing indentation,
                // it's likely building up to deep nesting
                if currentIndentLevel > lastIndentLevel {
                    consecutiveIndentedLines += 1
                } else {
                    consecutiveIndentedLines = 0
                }

                lastIndentLevel = currentIndentLevel

                // Trigger early if we have multiple consecutive increasing indents
                // or if we've already exceeded the depth threshold
                if maxDepth > maxAllowedDepth || consecutiveIndentedLines >= 4 {
                    return true
                }
            } else {
                // Reset consecutive counter if we hit a non-list line
                consecutiveIndentedLines = 0
                lastIndentLevel = 0
            }
        }

        return false
    }

    private func isNumberedListItem(_ line: String) -> Bool {
        // Check for numbered list items like "1. ", "10. ", etc.
        let pattern = "^\\d+\\. "
        return line.range(of: pattern, options: .regularExpression) != nil
    }

    // MARK: - Component Views

    private var messageContent: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.xs.rawValue) {
            messageHeader

            messageBody

            // Display attachments (images and text snippets) if present
            if !message.images.isEmpty || !message.texts.isEmpty {
                messageAttachments
            }

            Spacer(minLength: DesignSystem.Spacing.medium.rawValue)
        }
    }

    private var messageHeader: some View {
        HStack(spacing: DesignSystem.Spacing.xs.rawValue) {
            Text(message.role == .user ? "User" : message.modelName.isEmpty ? "Assistant" : message.modelName)
                .font(DesignSystem.Typography.caption)
                .foregroundColor(DesignSystem.Colors.textSecondary)

            Spacer()

            // Delete button
            buttonContainer {
                if isHovered && !chatViewModel.isProcessing {
                    deleteButton
                }
            }

            // Reload button for assistant messages only
            if message.role == .assistant {
                buttonContainer {
                    if isHovered && !chatViewModel.isProcessing {
                        reloadButton
                    }
                }
            }

            // Markdown toggle button
            if !hasDeepNesting {
                buttonContainer {
                    if isHovered && !message.content.isEmpty {
                        markdownToggleButton
                    }
                }
            }

            // Fixed-width container for copy button that's always present
            buttonContainer {
                if isHovered && !message.content.isEmpty {
                    copyButton
                }
            }

            // Deep nesting warning indicator
            if hasDeepNesting && !showRawMarkdown {
                deepNestingIndicator
            }

            // Truncated indicator - moved to after action buttons
            if message.wasTruncated {
                truncatedIndicator
            }

            // Error indicator - moved to after action buttons
            if let errorMessage = message.error {
                errorIndicator(errorMessage)
            }
        }
        .paddingHorizontal(DesignSystem.Spacing.medium)
        .padding(.top, DesignSystem.Spacing.medium.rawValue)
    }

    private var messageBody: some View {
        Group {
            if message.role == .assistant && message.content.isEmpty && chatViewModel.isProcessing {
                // Show typing indicator when assistant message is empty and we're processing
                TypingIndicator()
                    .paddingHorizontal(DesignSystem.Spacing.medium)
                    .padding(.vertical, -DesignSystem.Spacing.xs.rawValue)
            } else if hasDeepNesting {
                // Prioritize deep nesting check - show raw text immediately when detected
                ScrollView {
                    Text(message.content)
                        .font(.system(.body, design: .monospaced))
                        .paddingHorizontal(DesignSystem.Spacing.medium)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .frame(maxHeight: 400)
            } else if showRawMarkdown {
                // Show raw text when manually toggled
                ScrollView {
                    Text(message.content)
                        .font(.system(.body, design: .monospaced))
                        .paddingHorizontal(DesignSystem.Spacing.medium)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .frame(maxHeight: 400)
            } else {
                // Render message content as markdown only if no deep nesting detected
                MarkdownView(content: message.content, role: message.role)
                    .paddingHorizontal(DesignSystem.Spacing.medium)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var messageAttachments: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DesignSystem.Spacing.xs.rawValue) {
                // Use cached attachments if available
                let attachmentsToUse = cachedAttachments ?? sortedAttachments

                ForEach(attachmentsToUse, id: \.id) { attachment in
                    switch attachment.type {
                    case .image:
                        if attachment.index < message.images.count {
                            let messageImage = message.images[attachment.index]
                            ImagePreviewCell(
                                image: messageImage.image,
                                sourceApp: messageImage.sourceApp,
                                timestamp: messageImage.timestamp
                            )
                        }
                    case .text:
                        if attachment.index < message.texts.count {
                            let messageText = message.texts[attachment.index]
                            let capturedText = CapturedText(
                                text: messageText.text,
                                sourceApp: messageText.sourceApp,
                                timestamp: messageText.timestamp
                            )
                            TextPreviewCell(capturedText: capturedText)
                        }
                    }
                }
            }
            .paddingHorizontal(DesignSystem.Spacing.medium)
            .paddingVertical(DesignSystem.Spacing.xs)
        }
    }

    // Helper to sort attachments by timestamp - now a function to cache results
    private var sortedAttachments: [AttachmentElement] {
        cachedAttachments ?? calculateSortedAttachments()
    }

    private func calculateSortedAttachments() -> [AttachmentElement] {
        var elements: [AttachmentElement] = []

        // Add image elements
        for (index, image) in message.images.enumerated() {
            // Create a stable ID based on content instead of random UUID
            let idString = "img_\(image.id.uuidString)"
            elements.append(AttachmentElement(
                id: idString,
                type: .image,
                index: index,
                timestamp: image.timestamp
            ))
        }

        // Add text elements
        for (index, text) in message.texts.enumerated() {
            // Create a stable ID based on content instead of random UUID
            let idString = "txt_\(text.id.uuidString)"
            elements.append(AttachmentElement(
                id: idString,
                type: .text,
                index: index,
                timestamp: text.timestamp
            ))
        }

        // Sort by timestamp, newest first
        return elements.sorted { $0.timestamp > $1.timestamp }
    }

    private var messageBackground: some View {
        Group {
            if chatViewModel.messagePairPendingDeletion.contains(message.id) {
                DesignSystem.Colors.error.opacity(colorScheme == .dark ? 0.12 : 0.08)
            } else if message.error != nil {
                DesignSystem.Colors.error.opacity(colorScheme == .dark ? 0.15 : 0.1)
            } else if message.role == .user {
                DesignSystem.Colors.info.opacity(colorScheme == .dark ? 0.25 : 0.2)
            } else {
                DesignSystem.Colors.background.opacity(colorScheme == .dark ? 0.5 : 0.25)
            }
        }
    }

    private var errorOverlay: some View {
        Group {
            if chatViewModel.messagePairPendingDeletion.contains(message.id) {
                RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.rawValue)
                    .stroke(DesignSystem.Colors.error.opacity(colorScheme == .dark ? 0.6 : 0.5), lineWidth: 1.5)
            } else if message.error != nil {
                RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.rawValue)
                    .stroke(DesignSystem.Colors.error.opacity(colorScheme == .dark ? 0.4 : 0.3), lineWidth: DesignSystem.Layout.defaultStrokeWidth)
            } else {
                EmptyView()
            }
        }
    }

    // MARK: - Helper Views

    private func buttonContainer<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        ZStack {
            DesignSystem.Colors.clear
                .asIconButtonFrame()

            content()
        }
    }

    private var deleteButton: some View {
        Button {
            chatViewModel.deleteMessagePair(messageId: message.id)
        } label: {
            SystemImage(
                "trash",
                size: DesignSystem.Size.iconSmall,
                color: DesignSystem.Colors.textSecondary,
                opacity: isTrashButtonHovered ? DesignSystem.Opacity.full : DesignSystem.Opacity.high
            )
        }
        .asButtonContainer()
        .help("Delete message")
        .withHoverEffect($isTrashButtonHovered)
    }

    private var reloadButton: some View {
        Button {
            chatViewModel.regenerateResponse(forMessageId: message.id)
        } label: {
            SystemImage(
                "arrow.clockwise",
                size: DesignSystem.Size.iconSmall
            )
            .asIconButton(isHovered: isReloadButtonHovered)
        }
        .asButtonContainer()
        .help("Regenerate this response with a new completion")
        .withHoverEffect($isReloadButtonHovered)
    }

    private var markdownToggleButton: some View {
        Button {
            showRawMarkdown.toggle()
        } label: {
            SystemImage(
                showRawMarkdown ? "doc.text" : "doc.plaintext",
                size: DesignSystem.Size.iconSmall
            )
            .asIconButton(isHovered: isMarkdownToggleHovered)
        }
        .asButtonContainer()
        .help(showRawMarkdown ? "Show rendered markdown" : "Show raw markdown")
        .withHoverEffect($isMarkdownToggleHovered)
    }

    private var copyButton: some View {
        Button {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(message.content, forType: .string)

            // Show copied indicator
            showCopied = true
            DispatchQueue.main.asyncAfter(deadline: .now() + DesignSystem.Duration.notification.rawValue) {
                showCopied = false
            }
        } label: {
            SystemImage(
                showCopied ? "checkmark" : "doc.on.doc",
                size: DesignSystem.Size.iconSmall
            )
            .asIconButton(isHovered: isCopyButtonHovered)
        }
        .asButtonContainer()
        .help(showCopied ? "Copied to clipboard" : "Copy message")
        .withHoverEffect($isCopyButtonHovered)
    }

    private var deepNestingIndicator: some View {
        HStack(spacing: DesignSystem.Spacing.xs.rawValue) {
            SystemImage(
                "list.bullet.indent",
                size: DesignSystem.Size.iconSmall,
                color: DesignSystem.Colors.warning,
                opacity: DesignSystem.Opacity.full
            )

            Text("Deep List")
                .font(DesignSystem.Typography.caption)
                .foregroundColor(DesignSystem.Colors.warning)
        }
        .help("Deeply nested list detected - switched to plaintext for performance")
    }

    private var truncatedIndicator: some View {
        HStack(spacing: DesignSystem.Spacing.xs.rawValue) {
            SystemImage(
                "exclamationmark.triangle.fill",
                size: DesignSystem.Size.iconSmall,
                color: DesignSystem.Colors.warning,
                opacity: DesignSystem.Opacity.full
            )

            Text("Truncated")
                .font(DesignSystem.Typography.caption)
                .foregroundColor(DesignSystem.Colors.warning)
        }
    }

    private func errorIndicator(_ errorMessage: String) -> some View {
        HStack(spacing: DesignSystem.Spacing.xs.rawValue) {
            SystemImage(
                "exclamationmark.circle.fill",
                size: DesignSystem.Size.iconSmall,
                color: DesignSystem.Colors.error,
                opacity: DesignSystem.Opacity.full
            )

            Text("Error")
                .font(DesignSystem.Typography.caption)
                .foregroundColor(DesignSystem.Colors.error)
        }
        .help(errorMessage)
    }
}

// MARK: - Previews

// Extend the preview to show markdown formatting examples
#Preview("Markdown Modifier Usage") {
    VStack(spacing: DesignSystem.Spacing.large.rawValue) {
        MessageView(message: Message(role: .user, content: """
        # User Question

        This is some *emphasized* text and **bold** text.

        - List item 1
        - List item 2

        ```swift
        func helloWorld() {
            print("Hello, world!")
        }
        ```

        [Link to Apple](https://apple.com)
        """, images: []))
            .environmentObject(ChatViewModel())

        MessageView(message: Message(role: .assistant, content: """
        # Assistant Response

        I'll help you with that. Here's some *emphasized* text and **bold** text too.

        1. Ordered list item 1
        2. Ordered list item 2

        > This is a blockquote that should look nice

        ```python
        def hello_world():
            print("Hello, world!")
        ```

        Check out this [helpful link](https://www.example.com)!
        """, images: []))
            .environmentObject(ChatViewModel())
    }
    .padding()
}


#Preview("Text Styling") {
    TextStylePreview()
}

// MARK: - Attachment Element Types
private enum AttachmentType {
    case image
    case text
}

private struct AttachmentElement {
    let id: String // Changed to String for stable IDs
    let type: AttachmentType
    let index: Int
    let timestamp: Date
}
