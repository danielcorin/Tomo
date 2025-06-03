//
//  MessageActionButtons.swift
//  Tomo
//
//  Created by AI on 4/15/25.
//

import SwiftUI

struct MessageActionButtons: View {
    let message: Message
    let isHovered: Bool
    let hasDeepNesting: Bool
    @Binding var showRawMarkdown: Bool
    @Binding var showCopied: Bool
    @Binding var isCopyButtonHovered: Bool
    @Binding var isReloadButtonHovered: Bool
    @Binding var isTrashButtonHovered: Bool
    @Binding var isMarkdownToggleHovered: Bool
    @EnvironmentObject private var chatViewModel: ChatViewModel

    var body: some View {
        HStack(spacing: DesignSystem.Spacing.xs.rawValue) {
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

            // Copy button
            buttonContainer {
                if isHovered && !message.content.isEmpty {
                    copyButton
                }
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
                color: isTrashButtonHovered ? DesignSystem.Colors.destructive : DesignSystem.Colors.textSecondary
            )
        }
        .buttonStyle(.plain)
        .frame(width: DesignSystem.Size.iconLarge, height: DesignSystem.Size.iconLarge)
        .background(
            Circle()
                .fill(isTrashButtonHovered ? DesignSystem.Colors.destructive.opacity(DesignSystem.Opacity.hoverBackground) : Color.clear)
        )
        .help("Delete message")
        .onHover { hovering in
            withAnimation(.easeInOut(duration: DesignSystem.Duration.hover.value)) {
                isTrashButtonHovered = hovering
            }
            if hovering {
                NSCursor.pointingHand.push()
            } else {
                NSCursor.pop()
            }
        }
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
        .background(
            Circle()
                .fill(isReloadButtonHovered ? DesignSystem.Colors.textSecondary.opacity(DesignSystem.Opacity.hoverBackground) : Color.clear)
        )
        .help("Regenerate this response with a new completion")
        .onHover { hovering in
            withAnimation(.easeInOut(duration: DesignSystem.Duration.hover.value)) {
                isReloadButtonHovered = hovering
            }
            if hovering {
                NSCursor.pointingHand.push()
            } else {
                NSCursor.pop()
            }
        }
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
        .background(
            Circle()
                .fill(isMarkdownToggleHovered ? DesignSystem.Colors.textSecondary.opacity(DesignSystem.Opacity.hoverBackground) : Color.clear)
        )
        .help(showRawMarkdown ? "Show rendered markdown" : "Show raw markdown")
        .onHover { hovering in
            withAnimation(.easeInOut(duration: DesignSystem.Duration.hover.value)) {
                isMarkdownToggleHovered = hovering
            }
            if hovering {
                NSCursor.pointingHand.push()
            } else {
                NSCursor.pop()
            }
        }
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
                .fill(showCopied ? DesignSystem.Colors.successState.opacity(DesignSystem.Opacity.hoverBackground) : (isCopyButtonHovered ? DesignSystem.Colors.textSecondary.opacity(DesignSystem.Opacity.hoverBackground) : Color.clear))
        )
        .help(showCopied ? "Copied to clipboard" : "Copy message")
        .onHover { hovering in
            withAnimation(.easeInOut(duration: DesignSystem.Duration.hover.value)) {
                isCopyButtonHovered = hovering
            }
            if hovering {
                NSCursor.pointingHand.push()
            } else {
                NSCursor.pop()
            }
        }
    }
}
