//
//  MessageHeaderView.swift
//  Tomo
//

import SwiftUI

struct MessageHeaderView: View {
    let message: Message
    let isHovered: Bool
    let markdownFallbackReason: MarkdownRenderingFallbackReason?
    @Binding var showRawMarkdown: Bool
    @Binding var showCopied: Bool
    @Binding var isCopyButtonHovered: Bool
    @Binding var isReloadButtonHovered: Bool
    @Binding var isTrashButtonHovered: Bool
    @Binding var isMarkdownToggleHovered: Bool
    @EnvironmentObject private var chatViewModel: ChatViewModel

    var body: some View {
        HStack(spacing: DesignSystem.Spacing.xs.rawValue) {
            let displayName = message.role == .user ? "User" : message.modelName.isEmpty ? "Assistant" : message.modelName

            Text(displayName)
                .font(DesignSystem.Typography.caption)
                .foregroundColor(DesignSystem.Colors.textSecondary)
                .lineLimit(1)
                .truncationMode(.tail)
                .help(displayName) // Show full name on hover

            // Show persona indicator only for assistant messages with a persona
            if message.role == .assistant {
                PersonaIndicator(personaId: message.personaId)
            }

            Spacer()

            MessageActionButtons(
                message: message,
                isHovered: isHovered,
                markdownFallbackReason: markdownFallbackReason,
                showRawMarkdown: $showRawMarkdown,
                showCopied: $showCopied
            )

            MessageIndicators(
                message: message,
                markdownFallbackReason: markdownFallbackReason
            )
        }
        .paddingHorizontal(DesignSystem.Spacing.medium)
        .padding(.top, DesignSystem.Spacing.medium.rawValue)
    }
}
