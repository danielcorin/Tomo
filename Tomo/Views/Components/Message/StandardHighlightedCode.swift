//
//  StandardHighlightedCode.swift
//  Tomo
//
//  Created by AI on 4/16/25.
//

import MarkdownUI
import SwiftUI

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
            if let cached = HighlightrManager.shared.cachedHighlight(
                codeText,
                language: language,
                theme: currentTheme,
                colorScheme: colorScheme
            ) {
                highlightedText = cached
                return
            }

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
