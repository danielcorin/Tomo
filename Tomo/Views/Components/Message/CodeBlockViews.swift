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
