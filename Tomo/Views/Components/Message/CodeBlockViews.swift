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

    @State private var displayText: String = ""
    @State private var isStreaming: Bool = false
    @State private var streamingTimer: Timer?
    @State private var currentTheme: String = UserDefaults.standard.string(forKey: AppConfig.highlightThemeKey) ?? AppConfig.defaultHighlightTheme

    var body: some View {
        Group {
            // During streaming, show plain text for performance
            if isStreaming {
                Text(displayText)
                    .font(.system(size: 12))
                    .fontDesign(.monospaced)
                    .foregroundColor(DesignSystem.Colors.textPrimary)
                    .textSelection(.enabled)
                    .padding(DesignSystem.Spacing.base.rawValue)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                // When not streaming, show highlighted text
                if let highlightr = HighlightrManager.shared.getHighlightr(theme: currentTheme, colorScheme: colorScheme),
                   let highlighted = language.isEmpty ? highlightr.highlight(codeText) : highlightr.highlight(codeText, as: language),
                   let attributedStr = try? AttributedString(highlighted, including: \.appKit)
                {
                    Text(attributedStr)
                        .textSelection(.enabled)
                        .padding(DesignSystem.Spacing.base.rawValue)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    // Fallback to original configuration label
                    configuration.label
                        .padding(DesignSystem.Spacing.base.rawValue)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .markdownTextStyle {
                            FontFamilyVariant(.monospaced)
                            FontSize(.em(1.0))
                        }
                }
            }
        }
        .onAppear {
            displayText = codeText
        }
        .onChange(of: codeText) { oldValue, newValue in
            displayText = newValue

            // Mark as streaming
            isStreaming = true

            // Cancel existing timer
            streamingTimer?.invalidate()

            // Set timer to end streaming state after content stops changing
            streamingTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: false) { _ in
                isStreaming = false
            }
        }
        .onDisappear {
            streamingTimer?.invalidate()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("HighlightThemeChanged"))) { _ in
            currentTheme = UserDefaults.standard.string(forKey: AppConfig.highlightThemeKey) ?? AppConfig.defaultHighlightTheme
            // Force re-render by toggling streaming state
            isStreaming = false
        }
        .onChange(of: colorScheme) { _, _ in
            // Force re-render when color scheme changes
            isStreaming = false
        }
    }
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

                // Actual button that appears on hover
                if isHovered {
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
                    .help(showCopied ? "Copied to clipboard" : "Copy code")
                    .withHoverEffectAndCursor($isCopyButtonHovered)
                }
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
