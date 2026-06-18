//
//  CodeBlockViews.swift
//  Tomo
//
//  Created by AI on 4/16/25.
//

import MarkdownUI
import SwiftUI

struct HighlightedCodeBlockContent: View {
    let codeText: String
    let language: String
    let colorScheme: ColorScheme
    let configuration: CodeBlockConfiguration

    // Threshold for when to use optimized rendering
    private let largeCodeThreshold = 1500 // characters

    var body: some View {
        Group {
            if codeText.count > largeCodeThreshold {
                // For very large code blocks, use optimized NSTextView
                OptimizedCodeView(
                    code: codeText,
                    language: language,
                    colorScheme: colorScheme
                )
                .padding(DesignSystem.Spacing.base.rawValue)
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                // For smaller code blocks, use standard approach
                StandardHighlightedCode(
                    codeText: codeText,
                    language: language,
                    colorScheme: colorScheme,
                    configuration: configuration
                )
            }
        }
    }
}

// Optimized view for large code blocks using plain SwiftUI Text
struct OptimizedCodeView: View {
    let code: String
    let language: String
    let colorScheme: ColorScheme

    var body: some View {
        // For large code blocks, use plain SwiftUI Text with monospace font
        // This is more efficient than syntax highlighting but still performs well
        Text(code)
            .font(.system(size: 12))
            .fontDesign(.monospaced)
            .foregroundColor(DesignSystem.Colors.textPrimary)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// Standard highlighting for normal-sized code blocks
struct StandardHighlightedCode: View {
    let codeText: String
    let language: String
    let colorScheme: ColorScheme
    let configuration: CodeBlockConfiguration

    @State private var highlightedText: AttributedString?
    @State private var currentTheme: String = UserDefaults.standard
        .string(forKey: AppConfig.highlightThemeKey) ?? AppConfig.defaultHighlightTheme

    var body: some View {
        Group {
            if let highlightedText {
                Text(highlightedText)
                    .textSelection(.enabled)
                    .padding(DesignSystem.Spacing.base.rawValue)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text(codeText)
                    .font(.system(size: 12))
                    .fontDesign(.monospaced)
                    .foregroundColor(DesignSystem.Colors.textPrimary)
                    .textSelection(.enabled)
                    .padding(DesignSystem.Spacing.base.rawValue)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .task(id: HighlightKey(codeText: codeText, language: language, theme: currentTheme, colorScheme: colorScheme)) {
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard !Task.isCancelled else { return }
            highlightedText = HighlightrManager.shared.highlight(
                codeText,
                language: language,
                theme: currentTheme,
                colorScheme: colorScheme
            )
        }
        .onReceive(NotificationCenter.default.publisher(for: .highlightThemeChanged)) { _ in
            currentTheme = UserDefaults.standard.string(forKey: AppConfig.highlightThemeKey) ?? AppConfig.defaultHighlightTheme
        }
    }
}

private struct HighlightKey: Equatable {
    let codeText: String
    let language: String
    let theme: String
    let colorScheme: ColorScheme
}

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

// A container to handle the hover state for the code block
struct CodeBlockTopBarContainer: View {
    let language: String
    let codeText: String
    @State private var isHovered = false

    var body: some View {
        CodeBlockTopBar(language: language, codeText: codeText, isHovered: $isHovered)
            .onHover { hovering in
                isHovered = hovering
            }
    }
}
