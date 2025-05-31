//
//  MessageContentView.swift
//  Tomo
//
//  Created by AI on 4/15/25.
//

import SwiftUI
import MarkdownUI

struct MessageContentView: View {
    let message: Message
    let hasDeepNesting: Bool
    let showRawMarkdown: Bool
    @EnvironmentObject private var chatViewModel: ChatViewModel

    var body: some View {
        Group {
            if message.role == .assistant && message.content.isEmpty && chatViewModel.isProcessing {
                // Show typing indicator when assistant message is empty and we're processing
                TypingIndicator()
                    .paddingHorizontal(DesignSystem.Spacing.medium)
                    .padding(.vertical, -DesignSystem.Spacing.xs.rawValue)
            } else if hasDeepNesting {
                // Prioritize deep nesting check - show raw text immediately when detected
                plaintextView
            } else if showRawMarkdown {
                // Show raw text when manually toggled
                plaintextView
            } else {
                // Render message content as markdown only if no deep nesting detected
                MarkdownView(content: message.content, role: message.role)
                    .paddingHorizontal(DesignSystem.Spacing.medium)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var plaintextView: some View {
        ScrollView {
            Text(message.content)
                .font(.system(.body, design: .monospaced))
                .paddingHorizontal(DesignSystem.Spacing.medium)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
        }
        .frame(maxHeight: 400)
    }
}
