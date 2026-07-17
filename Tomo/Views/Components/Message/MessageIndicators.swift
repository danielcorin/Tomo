//
//  MessageIndicators.swift
//  Tomo
//

import SwiftUI

struct MessageIndicators: View {
    let message: Message
    let markdownFallbackReason: MarkdownRenderingFallbackReason?

    @State private var isMarkdownFallbackHovered = false
    @State private var isTruncatedHovered = false
    @State private var isErrorHovered = false

    var body: some View {
        HStack(spacing: DesignSystem.Spacing.xs.rawValue) {
            if let markdownFallbackReason {
                markdownFallbackIndicator(for: markdownFallbackReason)
            }

            // Truncated indicator
            if message.wasTruncated {
                truncatedIndicator
            }

            // Error indicator
            if let errorMessage = message.error {
                errorIndicator(errorMessage)
            }
        }
    }

    private func markdownFallbackIndicator(for reason: MarkdownRenderingFallbackReason) -> some View {
        HStack(spacing: DesignSystem.Spacing.xs.rawValue) {
            SystemImage(
                reason.systemImage,
                size: DesignSystem.Size.iconSmall,
                color: DesignSystem.Colors.warning,
                opacity: DesignSystem.Opacity.full
            )

            Text(reason.label)
                .font(DesignSystem.Typography.caption)
                .foregroundColor(DesignSystem.Colors.warning)
        }
        .help(reason.helpText)
        .withHoverEffectAndCursor($isMarkdownFallbackHovered)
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
        .withHoverEffectAndCursor($isErrorHovered)
    }
}

private extension MarkdownRenderingFallbackReason {
    var systemImage: String {
        switch self {
        case .deeplyNestedList:
            return "list.bullet.indent"
        case .excessiveInlineContent:
            return "doc.plaintext"
        }
    }

    var label: String {
        switch self {
        case .deeplyNestedList:
            return "Deep List"
        case .excessiveInlineContent:
            return "Large Markdown"
        }
    }

    var helpText: String {
        switch self {
        case .deeplyNestedList:
            return "Deeply nested list detected — switched to plaintext for reliable rendering"
        case .excessiveInlineContent:
            return "Markdown has too many inline elements to render safely — switched to plaintext"
        }
    }
}
