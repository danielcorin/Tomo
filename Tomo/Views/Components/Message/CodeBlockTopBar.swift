//
//  CodeBlockTopBar.swift
//  Tomo
//
//  Created by AI on 4/16/25.
//

import SwiftUI

struct CodeBlockTopBar: View {
    let language: String
    @State private var showCopied = false
    @State private var isCopyButtonHovered = false
    let codeText: String
    @Environment(\.colorScheme) private var colorScheme
    @Binding var isHovered: Bool

    var body: some View {
        HStack {
            if !language.isEmpty {
                Text(language)
                    .font(.system(size: 12))
                    .foregroundColor(DesignSystem.Colors.textSecondary)
                    .padding(.leading, DesignSystem.Spacing.base.rawValue)
            }

            Spacer()

            // Always reserve space for the button
            ZStack {
                // Invisible placeholder to maintain layout
                Image(systemName: "doc.on.doc")
                    .font(.system(size: DesignSystem.Size.iconSmall))
                    .foregroundColor(DesignSystem.Colors.clear)
                    .frame(width: DesignSystem.Size.iconLarge, height: DesignSystem.Size.iconLarge)

                // Actual button: kept in the accessibility tree, shown visually on hover
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(codeText, forType: .string)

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
                .opacity(isHovered || showCopied ? 1 : 0)
                .help(showCopied ? "Copied to clipboard" : "Copy code")
                .accessibilityLabel(showCopied ? "Copied to clipboard" : "Copy code")
                .accessibilityAddTraits(.isButton)
                .withHoverEffectAndCursor($isCopyButtonHovered)
            }
            .padding(.trailing, DesignSystem.Spacing.base.rawValue)
        }
        .frame(height: DesignSystem.Size.iconLarge)
        .padding(.vertical, DesignSystem.Spacing.tiny.rawValue)
        .background(colorScheme == .dark ? Color.black.opacity(DesignSystem.Opacity.light + 0.1) : Color.gray.opacity(DesignSystem.Opacity.ultraLight))
    }
}
