//
//  MessageIndicators.swift
//  Tomo
//
//  Created by AI on 4/15/25.
//

import SwiftUI

struct MessageIndicators: View {
    let message: Message
    let hasDeepNesting: Bool
    let showRawMarkdown: Bool

    @State private var isDeepNestingHovered = false
    @State private var isTruncatedHovered = false
    @State private var isErrorHovered = false

    var body: some View {
        HStack(spacing: DesignSystem.Spacing.xs.rawValue) {
            // Deep nesting warning indicator
            if hasDeepNesting && !showRawMarkdown {
                deepNestingIndicator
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
        .withHoverEffectAndCursor($isDeepNestingHovered)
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
        .withHoverEffectAndCursor($isTruncatedHovered)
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
