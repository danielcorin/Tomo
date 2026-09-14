//
//  MessageContentView.swift
//  Tomo
//

import MarkdownUI
import SwiftUI

struct MessageContentView: View {
    let message: Message
    let markdownFallbackReason: MarkdownRenderingFallbackReason?
    @Binding var showRawMarkdown: Bool
    @EnvironmentObject private var chatViewModel: ChatViewModel
    @EnvironmentObject private var appState: AppState

    var body: some View {
        Group {
            if message.role == .assistant && message.content.isEmpty && chatViewModel.isProcessing
                && chatViewModel.messages.last?.id == message.id && !message.isThinking {
                // Show typing indicator when assistant message is empty and we're processing
                TypingIndicator()
                    .paddingHorizontal(DesignSystem.Spacing.medium)
                    .padding(.vertical, -DesignSystem.Spacing.xs.rawValue)
            } else if message.content.isEmpty {
                EmptyView()
            } else if markdownFallbackReason != nil {
                // Avoid MarkdownUI structures that can overflow SwiftUI's text/layout stack.
                plaintextView
            } else if showRawMarkdown || !appState.searchService.searchQuery.isEmpty {
                // Show raw text when manually toggled OR when searching
                plaintextView
            } else {
                // Render message content as markdown only when its structure is safe.
                MarkdownView(content: message.content, role: message.role, allowTextSelection: false)
                    .paddingHorizontal(DesignSystem.Spacing.medium)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .onTapGesture(count: 2) {
            if markdownFallbackReason == nil && !message.content.isEmpty {
                showRawMarkdown.toggle()
            }
        }
    }

    private var plaintextView: some View {
        Group {
            if !appState.searchService.searchQuery.isEmpty, let matchData = appState.searchService.searchMatches.first(where: { $0.messageId == message.id }) {
                let currentMatch = appState.searchService.getCurrentMatch()
                let isCurrentMatch = currentMatch?.messageId == message.id
                let currentMatchRange = isCurrentMatch ? matchData.ranges[safe: (currentMatch?.rangeIndex ?? 0)] : nil

                HighlightedText(
                    text: message.content,
                    searchQuery: appState.searchService.searchQuery,
                    isCurrentMatch: isCurrentMatch,
                    matchRanges: matchData.ranges,
                    currentMatchRange: currentMatchRange,
                    messageId: message.id
                )
                .font(.system(.body, design: .monospaced))
                .paddingHorizontal(DesignSystem.Spacing.medium)
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text(message.content)
                    .font(.system(.body, design: .monospaced))
                    .paddingHorizontal(DesignSystem.Spacing.medium)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
        }
    }
}

extension Array {
    subscript(safe index: Int) -> Element? {
        return indices.contains(index) ? self[index] : nil
    }
}
