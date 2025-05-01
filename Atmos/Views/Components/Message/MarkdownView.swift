//
//  MarkdownView.swift
//  Atmos
//
//  Created by AI on 4/16/25.
//

import SwiftUI
import MarkdownUI

// Dedicated Markdown View component
struct MarkdownView: View {
    let content: String
    let role: MessageRole

    var body: some View {
        Markdown(content)
            .markdownStyle(for: role)
    }
}

extension View {
    func markdownStyle(for role: MessageRole = .assistant) -> some View {
        self.modifier(MarkdownStyleModifier(role: role))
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
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .padding(.leading, 8)
            }

            Spacer()

            // Always reserve space for the button
            ZStack {
                // Invisible placeholder to maintain layout
                Image(systemName: "doc.on.doc")
                    .font(.system(size: 10))
                    .foregroundColor(.clear)
                    .padding(.trailing, 8)

                // Actual button that appears on hover
                if isHovered {
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(codeText, forType: .string)

                        // Show copied indicator
                        showCopied = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                            showCopied = false
                        }
                    } label: {
                        Image(systemName: showCopied ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 10))
                            .foregroundColor(.secondary.opacity(0.7))
                            .opacity(isCopyButtonHovered ? 1.0 : 0.7)
                            .padding(.trailing, 8)
                    }
                    .buttonStyle(PlainButtonStyle())
                    .help(showCopied ? "Copied to clipboard" : "Copy code")
                    .onHover { hovering in
                        isCopyButtonHovered = hovering
                    }
                    .transition(.opacity)
                }
            }
        }
        .frame(height: 18) // Fixed height for the top bar
        .padding(.vertical, 2)
        .background(colorScheme == .dark ? Color.black.opacity(0.3) : Color.gray.opacity(0.1))
    }
}

struct MarkdownStyleModifier: ViewModifier {
    let role: MessageRole
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .markdownTheme(markdownTheme)
            .textSelection(.enabled)
    }

    // Custom markdown theme that matches the app style
    private var markdownTheme: Theme {
        let baseTheme = Theme.gitHub

        return baseTheme
            .text {
                FontSize(.em(1.0))
            }
            .code {
                FontFamilyVariant(.monospaced)
                FontSize(.em(0.85))
                ForegroundColor(.primary.opacity(0.8))
                BackgroundColor(colorScheme == .dark ? Color.white.opacity(0.05) : Color.black.opacity(0.03))
            }
            .codeBlock { configuration in
                let codeText = configuration.content
                let language = configuration.language ?? ""
                let backgroundColor = colorScheme == .dark ? Color.white.opacity(0.05) : Color.black.opacity(0.03)

                VStack(spacing: 0) {
                    CodeBlockTopBarContainer(language: language, codeText: codeText)

                    ScrollView(.horizontal) {
                        configuration.label
                            .padding(8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .markdownTextStyle {
                                FontFamilyVariant(.monospaced)
                                FontSize(.em(0.85))
                            }
                    }
                    .background(backgroundColor)
                }
                .background(backgroundColor)
                .cornerRadius(6)
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(colorScheme == .dark ? Color.white.opacity(0.1) : Color.black.opacity(0.1), lineWidth: 1)
                )
                .markdownMargin(top: .em(0.8), bottom: .em(1))
            }
            .heading1 { configuration in
                configuration.label
                    .markdownMargin(top: .em(1), bottom: .em(0.5))
                    .markdownTextStyle {
                        FontWeight(.bold)
                        FontSize(.em(1.3))
                    }
            }
            .heading2 { configuration in
                configuration.label
                    .markdownMargin(top: .em(0.8), bottom: .em(0.4))
                    .markdownTextStyle {
                        FontWeight(.semibold)
                        FontSize(.em(1.2))
                    }
            }
            .heading3 { configuration in
                configuration.label
                    .markdownMargin(top: .em(0.6), bottom: .em(0.3))
                    .markdownTextStyle {
                        FontWeight(.semibold)
                        FontSize(.em(1.1))
                    }
            }
            .blockquote { configuration in
                configuration.label
                    .padding(.vertical, 4)
                    .padding(.leading, 12)
                    .overlay(
                        Rectangle()
                            .frame(width: 4)
                            .foregroundColor(role == .user ?
                                            (colorScheme == .dark ? Color.blue.opacity(0.6) : Color.blue.opacity(0.4)) :
                                            (colorScheme == .dark ? Color.gray.opacity(0.6) : Color.gray.opacity(0.4))),
                        alignment: .leading
                    )
                    .background(colorScheme == .dark ? Color.white.opacity(0.03) : Color.black.opacity(0.02))
                    .cornerRadius(4)
            }
            .table { configuration in
                configuration.label
                    .markdownTableBorderStyle(
                        TableBorderStyle(
                            color: colorScheme == .dark ? Color.white.opacity(0.3) : Color.black.opacity(0.2),
                            width: 1
                        )
                    )
                    .markdownTableBackgroundStyle(
                        .alternatingRows(
                            colorScheme == .dark ? Color.white.opacity(0.07) : Color.black.opacity(0.03),
                            colorScheme == .dark ? Color.clear : Color.clear,
                            header: colorScheme == .dark ? Color.white.opacity(0.1) : Color.black.opacity(0.07)
                        )
                    )
            }
            .link {
                let linkColor = role == .user ?
                                (colorScheme == .dark ? Color.blue.opacity(0.9) : Color.blue) :
                                (colorScheme == .dark ? Color.cyan.opacity(0.9) : Color.cyan)
                ForegroundColor(linkColor)
                UnderlineStyle(.single)
            }
            .bulletedListMarker(.circle)
            .numberedListMarker(.decimal)
            .listItem { configuration in
                configuration.label
                    .markdownMargin(top: .em(0.2), bottom: .em(0.2))
            }
            .thematicBreak {
                Divider()
                    .background(colorScheme == .dark ? Color.white.opacity(0.3) : Color.black.opacity(0.2))
                    .markdownMargin(top: .em(1), bottom: .em(1))
            }
            .taskListMarker { configuration in
                let color = role == .user ?
                          (colorScheme == .dark ? Color.blue.opacity(0.9) : Color.blue) :
                          (colorScheme == .dark ? Color.gray.opacity(0.9) : Color.gray)
                Image(systemName: configuration.isCompleted ? "checkmark.square.fill" : "square")
                    .foregroundColor(color)
                    .imageScale(.small)
                    .relativeFrame(minWidth: .em(1.5), alignment: .trailing)
            }
            .strong {
                FontWeight(.bold)
                if role == .user && colorScheme == .dark {
                    ForegroundColor(.white)
                }
            }
            .emphasis {
                FontStyle(.italic)
            }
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
                withAnimation(.easeInOut(duration: 0.2)) {
                    isHovered = hovering
                }
            }
    }
}

// Preview for the markdown view
#Preview {
    VStack(spacing: 20) {
        // Assistant style
        MarkdownView(content: """
        # Markdown Preview

        This is an **example** of the Markdown styling in Atmos.

        ```swift
        struct MarkdownView: View {
            let content: String
            let role: MessageRole
        }
        ```

        > Blockquotes look like this
        """, role: .assistant)
        .padding()
        .background(Color.gray.opacity(0.1))
        .cornerRadius(8)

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
        .cornerRadius(8)
    }
    .padding()
}
