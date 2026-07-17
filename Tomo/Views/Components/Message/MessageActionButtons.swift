//
//  MessageActionButtons.swift
//  Tomo
//

import SwiftUI

struct MessageActionButtons: View {
    let message: Message
    let isHovered: Bool
    let markdownFallbackReason: MarkdownRenderingFallbackReason?
    @Binding var showRawMarkdown: Bool
    @Binding var showCopied: Bool
    @EnvironmentObject private var chatViewModel: ChatViewModel

    @State private var isCopyButtonHovered: Bool = false
    @State private var isReloadButtonHovered: Bool = false
    @State private var isTrashButtonHovered: Bool = false
    @State private var isMarkdownToggleHovered: Bool = false

    var body: some View {
        HStack(spacing: DesignSystem.Spacing.xs.rawValue) {
            // Delete button
            if !chatViewModel.isProcessing {
                buttonContainer(isVisible: isHovered) {
                    deleteButton
                }
            } else {
                buttonContainer(isVisible: false) { EmptyView() }
            }

            // Reload button for assistant messages only
            if message.role == .assistant {
                if !chatViewModel.isProcessing {
                    buttonContainer(isVisible: isHovered) {
                        reloadButton
                    }
                } else {
                    buttonContainer(isVisible: false) { EmptyView() }
                }
            }

            // Markdown toggle button
            if markdownFallbackReason == nil && !message.content.isEmpty {
                buttonContainer(isVisible: isHovered) {
                    markdownToggleButton
                }
            }

            // Copy button
            if !message.content.isEmpty {
                buttonContainer(isVisible: isHovered) {
                    copyButton
                }
            }
        }
    }

    // MARK: - Helper Views

    private func buttonContainer<Content: View>(
        isVisible: Bool,
        @ViewBuilder content: () -> Content
    ) -> some View {
        ZStack {
            DesignSystem.Colors.clear
                .asIconButtonFrame()

            content()
                .opacity(isVisible ? 1 : 0)
        }
    }

    private var deleteButton: some View {
        Button {
            chatViewModel.deleteMessagePair(messageId: message.id)
        } label: {
            SystemImage(
                "trash",
                size: DesignSystem.Size.iconSmall,
                color: isTrashButtonHovered ? DesignSystem.Colors.destructive : DesignSystem.Colors.textSecondary
            )
        }
        .buttonStyle(.plain)
        .frame(width: DesignSystem.Size.iconLarge, height: DesignSystem.Size.iconLarge)
        .help("Delete message")
        .accessibilityLabel("Delete message")
        .accessibilityAddTraits(.isButton)
        .withHoverEffectAndCursor($isTrashButtonHovered)
    }

    private var reloadButton: some View {
        Button {
            chatViewModel.regenerateResponse(forMessageId: message.id)
        } label: {
            SystemImage(
                "arrow.clockwise",
                size: DesignSystem.Size.iconSmall,
                color: isReloadButtonHovered ? DesignSystem.Colors.textPrimary : DesignSystem.Colors.textSecondary
            )
        }
        .buttonStyle(.plain)
        .frame(width: DesignSystem.Size.iconLarge, height: DesignSystem.Size.iconLarge)
        .help("Regenerate this response with a new completion")
        .accessibilityLabel("Regenerate response")
        .accessibilityAddTraits(.isButton)
        .withHoverEffectAndCursor($isReloadButtonHovered)
    }

    private var markdownToggleButton: some View {
        Button {
            showRawMarkdown.toggle()
        } label: {
            SystemImage(
                showRawMarkdown ? "doc.text" : "doc.plaintext",
                size: DesignSystem.Size.iconSmall,
                color: isMarkdownToggleHovered ? DesignSystem.Colors.textPrimary : DesignSystem.Colors.textSecondary
            )
        }
        .buttonStyle(.plain)
        .frame(width: DesignSystem.Size.iconLarge, height: DesignSystem.Size.iconLarge)
        .help(showRawMarkdown ? "Show rendered markdown" : "Show raw markdown")
        .accessibilityLabel(showRawMarkdown ? "Show rendered markdown" : "Show raw markdown")
        .accessibilityAddTraits(.isButton)
        .withHoverEffectAndCursor($isMarkdownToggleHovered)
    }

    private var copyButton: some View {
        Button {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(message.content, forType: .string)

            // Show copied indicator
            showCopied = true
            DispatchQueue.main.asyncAfter(deadline: .now() + DesignSystem.Duration.notification.value) {
                showCopied = false
            }
        } label: {
            SystemImage(
                showCopied ? "checkmark" : "doc.on.doc",
                size: DesignSystem.Size.iconSmall,
                color: showCopied ? DesignSystem.Colors.successState : (isCopyButtonHovered ? DesignSystem.Colors.textPrimary : DesignSystem.Colors.textSecondary)
            )
        }
        .buttonStyle(.plain)
        .frame(width: DesignSystem.Size.iconLarge, height: DesignSystem.Size.iconLarge)
        .background(
            Circle()
                .fill(showCopied ? DesignSystem.Colors.successState.opacity(DesignSystem.Opacity.hoverBackground) : Color.clear)
        )
        .help(showCopied ? "Copied to clipboard" : "Copy message")
        .accessibilityLabel(showCopied ? "Copied to clipboard" : "Copy message")
        .accessibilityAddTraits(.isButton)
        .withHoverEffectAndCursor($isCopyButtonHovered)
    }
}
