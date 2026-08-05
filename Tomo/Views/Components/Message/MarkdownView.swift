//
//  MarkdownView.swift
//  Tomo
//

import MarkdownUI
import SwiftUI

// Dedicated Markdown View component
struct MarkdownView: View {
    let content: String
    let role: MessageRole
    let allowTextSelection: Bool

    init(content: String, role: MessageRole, allowTextSelection: Bool = true) {
        self.content = content
        self.role = role
        self.allowTextSelection = allowTextSelection
    }

    var body: some View {
        Markdown(content)
            .markdownStyle(for: role, allowTextSelection: allowTextSelection)
    }
}

extension View {
    func markdownStyle(for role: MessageRole = .assistant, allowTextSelection: Bool = true) -> some View {
        modifier(MarkdownStyleModifier(role: role, allowTextSelection: allowTextSelection))
    }
}

struct MarkdownStyleModifier: ViewModifier {
    let role: MessageRole
    let allowTextSelection: Bool
    @Environment(\.colorScheme) private var colorScheme

    private static var themeCache: [String: Theme] = [:]

    private static func theme(for role: MessageRole, colorScheme: ColorScheme) -> Theme {
        let key = "\(role)-\(colorScheme)"
        if let cached = themeCache[key] {
            return cached
        }
        let theme = MarkdownThemeBuilder.theme(for: role, colorScheme: colorScheme)
        themeCache[key] = theme
        return theme
    }

    func body(content: Content) -> some View {
        let theme = Self.theme(for: role, colorScheme: colorScheme)
        if allowTextSelection {
            content
                .markdownTheme(theme)
                .textSelection(.enabled)
        } else {
            content
                .markdownTheme(theme)
        }
    }
}

// Preview for the markdown view
#Preview {
    VStack(spacing: 20) {
        // Assistant style
        MarkdownView(content: """
        # Markdown Preview

        This is an **example** of the Markdown styling in Tomo.

        ```swift
        struct MarkdownView: View {
            let content: String
            let role: MessageRole
        }
        ```

        > Blockquotes look like this
        """, role: .assistant)
            .padding()
            .background(DesignSystem.Colors.background)
            .cornerRadius(DesignSystem.Radius.medium)

        // User style
        MarkdownView(content: """
        # User Style

        Here's how markdown looks with **user** role applied.

        1. First item
        2. Second item
           - Nested item
        """, role: .user)
            .padding()
            .background(Color.blue.opacity(0.1))
            .cornerRadius(DesignSystem.Radius.medium)
    }
    .padding()
}
