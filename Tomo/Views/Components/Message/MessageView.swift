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
    @State private var disableFrostedGlass = AppConfig.isFrostedGlassDisabled
    // Memoization for attachment elements to prevent recalculation
    @State private var cachedAttachments: [AttachmentElement]? = nil

    // Computed property for deep nesting detection - checks immediately and updates automatically
    private var hasDeepNesting: Bool {
        DeepNestingDetector.detectDeeplyNestedLists(in: message.content)
    }

        // Context menu items for message indicators
    private var contextMenuItems: some View {
        Group {
            // Deep nesting menu item
            if hasDeepNesting && !showRawMarkdown {
                Button {
                    showRawMarkdown.toggle()
                } label: {
                    Label("Switch to Plaintext", systemImage: "list.bullet.indent")
                }

                Divider()
            }

            // Standard message actions
            if !hasDeepNesting && !message.content.isEmpty {
                Button {
                    showRawMarkdown.toggle()
                } label: {
                    Label(showRawMarkdown ? "Show Rendered Markdown" : "Show Raw Markdown",
                          systemImage: showRawMarkdown ? "doc.text" : "doc.plaintext")
                }
            }

            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(message.content, forType: .string)
            } label: {
                Label("Copy Message", systemImage: "doc.on.doc")
            }

            if message.role == .assistant {
                Button {
                    chatViewModel.regenerateResponse(forMessageId: message.id)
                } label: {
                    Label("Regenerate Response", systemImage: "arrow.clockwise")
                }
                .disabled(chatViewModel.isProcessing)
            }

            Button {
                chatViewModel.deleteMessagePair(messageId: message.id)
            } label: {
                Label("Delete Message", systemImage: "trash")
            }
            .disabled(chatViewModel.isProcessing)
        }
    }

    var body: some View {
        messageContent
            .background(messageBackground)
            .overlay(errorOverlay)
            .cornerRadius(DesignSystem.Radius.medium.rawValue)
            .contextMenu {
                contextMenuItems
            }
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
                disableFrostedGlass = AppConfig.isFrostedGlassDisabled
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("OpacitySettingsChanged"))) { _ in
                disableFrostedGlass = AppConfig.isFrostedGlassDisabled
            }
    }

    // MARK: - Component Views

    private var messageContent: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.xs.rawValue) {
            MessageHeaderView(
                message: message,
                isHovered: isHovered,
                hasDeepNesting: hasDeepNesting,
                showRawMarkdown: $showRawMarkdown,
                showCopied: $showCopied,
                isCopyButtonHovered: $isCopyButtonHovered,
                isReloadButtonHovered: $isReloadButtonHovered,
                isTrashButtonHovered: $isTrashButtonHovered,
                isMarkdownToggleHovered: $isMarkdownToggleHovered
            )

            MessageContentView(
                message: message,
                hasDeepNesting: hasDeepNesting,
                showRawMarkdown: $showRawMarkdown
            )

            // Display attachments (images and text snippets) if present
            if !message.images.isEmpty || !message.texts.isEmpty {
                messageAttachments
            }

            Spacer(minLength: DesignSystem.Spacing.medium.rawValue)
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
                                bundleIdentifier: messageImage.bundleIdentifier,
                                timestamp: messageImage.timestamp
                            )
                        }
                    case .text:
                        if attachment.index < message.texts.count {
                            let messageText = message.texts[attachment.index]
                            let capturedText = CapturedText(
                                text: messageText.text,
                                sourceApp: messageText.sourceApp,
                                bundleIdentifier: messageText.bundleIdentifier,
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
                DesignSystem.Colors.error.opacity(colorScheme == .dark ? DesignSystem.Opacity.ultraLight : DesignSystem.Opacity.ultraLight)
            } else if message.error != nil {
                DesignSystem.Colors.error.opacity(colorScheme == .dark ? DesignSystem.Opacity.light : DesignSystem.Opacity.ultraLight)
            } else if message.role == .user {
                DesignSystem.Colors.info.opacity(colorScheme == .dark ? DesignSystem.Opacity.light : DesignSystem.Opacity.light)
            } else {
                DesignSystem.Colors.background.opacity(colorScheme == .dark ? DesignSystem.Opacity.high : DesignSystem.Opacity.medium)
            }
        }
    }

    private var errorOverlay: some View {
        Group {
            if chatViewModel.messagePairPendingDeletion.contains(message.id) {
                RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.rawValue)
                    .stroke(DesignSystem.Colors.error.opacity(colorScheme == .dark ? DesignSystem.Opacity.medium : DesignSystem.Opacity.medium), lineWidth: 1.5)
            } else if message.error != nil {
                RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.rawValue)
                    .stroke(DesignSystem.Colors.error.opacity(colorScheme == .dark ? DesignSystem.Opacity.light : DesignSystem.Opacity.light), lineWidth: DesignSystem.Layout.defaultStrokeWidth)
            } else {
                EmptyView()
            }
        }
    }
}

// MARK: - Attachment Element Types
private enum AttachmentType {
    case image
    case text
}

private struct AttachmentElement {
    let id: String
    let type: AttachmentType
    let index: Int
    let timestamp: Date
}

// MARK: - Previews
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
