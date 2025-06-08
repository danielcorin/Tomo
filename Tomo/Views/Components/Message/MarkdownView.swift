//
//  MarkdownView.swift
//  Tomo
//
//  Created by AI on 4/16/25.
//

import SwiftUI
import MarkdownUI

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
        self.modifier(MarkdownStyleModifier(role: role, allowTextSelection: allowTextSelection))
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
                    .font(DesignSystem.Typography.caption)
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
                            .fill(showCopied ? DesignSystem.Colors.successState.opacity(DesignSystem.Opacity.hoverBackground) : (isCopyButtonHovered ? DesignSystem.Colors.textSecondary.opacity(DesignSystem.Opacity.hoverBackground) : Color.clear))
                    )
                    .help(showCopied ? "Copied to clipboard" : "Copy code")
                    .withHoverEffectAndCursor($isCopyButtonHovered)
                    .transition(.opacity)
                }
            }
            .padding(.trailing, DesignSystem.Spacing.base.rawValue)
        }
        .frame(height: DesignSystem.Size.iconLarge)
        .padding(.vertical, DesignSystem.Spacing.tiny.rawValue)
        .background(colorScheme == .dark ? Color.black.opacity(DesignSystem.Opacity.light + 0.1) : Color.gray.opacity(DesignSystem.Opacity.ultraLight))
    }
}

struct MarkdownStyleModifier: ViewModifier {
    let role: MessageRole
    let allowTextSelection: Bool
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        if allowTextSelection {
            content
                .markdownTheme(markdownTheme)
                .textSelection(.enabled)
        } else {
            content
                .markdownTheme(markdownTheme)
        }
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
                ForegroundColor(DesignSystem.Colors.textPrimary.opacity(DesignSystem.Opacity.high))
                BackgroundColor(colorScheme == .dark ?
                  DesignSystem.Colors.textPrimary.opacity(DesignSystem.Opacity.ultraLight) :
                  DesignSystem.Colors.textPrimary.opacity(DesignSystem.Opacity.ultraLight / 3))
            }
            .codeBlock { configuration in
                let codeText = configuration.content
                let language = configuration.language ?? ""
                let backgroundColor = colorScheme == .dark ?
                  DesignSystem.Colors.textPrimary.opacity(DesignSystem.Opacity.ultraLight) :
                  DesignSystem.Colors.textPrimary.opacity(DesignSystem.Opacity.ultraLight / 3)

                VStack(spacing: 0) {
                    CodeBlockTopBarContainer(language: language, codeText: codeText)

                    ScrollView(.horizontal) {
                        configuration.label
                            .padding(DesignSystem.Spacing.base.rawValue)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .markdownTextStyle {
                                FontFamilyVariant(.monospaced)
                                FontSize(.em(0.85))
                            }
                    }
                    .background(backgroundColor)
                }
                .background(backgroundColor)
                .cornerRadius(DesignSystem.Radius.base.rawValue)
                .overlay(
                    RoundedRectangle(cornerRadius: DesignSystem.Radius.base.rawValue)
                        .stroke(colorScheme == .dark ?
                          DesignSystem.Colors.textPrimary.opacity(DesignSystem.Opacity.ultraLight) :
                          DesignSystem.Colors.textPrimary.opacity(DesignSystem.Opacity.ultraLight),
                          lineWidth: DesignSystem.Layout.defaultStrokeWidth)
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
                    .padding(.vertical, DesignSystem.Spacing.xs.rawValue)
                    .padding(.leading, DesignSystem.Spacing.standard.rawValue)
                    .overlay(
                        Rectangle()
                            .frame(width: DesignSystem.Spacing.xs.rawValue)
                            .foregroundColor(role == .user ?
                                            (colorScheme == .dark ? DesignSystem.Colors.info.opacity(DesignSystem.Opacity.medium + 0.1) :
                                                                   DesignSystem.Colors.info.opacity(DesignSystem.Opacity.medium - 0.1)) :
                                            (colorScheme == .dark ? DesignSystem.Colors.textTertiary.opacity(DesignSystem.Opacity.medium + 0.1) :
                                                                   DesignSystem.Colors.textTertiary.opacity(DesignSystem.Opacity.medium - 0.1))),
                        alignment: .leading
                    )
                    .background(colorScheme == .dark ?
                      DesignSystem.Colors.textPrimary.opacity(DesignSystem.Opacity.ultraLight / 3) :
                      DesignSystem.Colors.textPrimary.opacity(DesignSystem.Opacity.ultraLight / 5))
                    .cornerRadius(DesignSystem.Radius.small.rawValue)
            }
            .table { configuration in
                configuration.label
                    .markdownTableBorderStyle(
                        TableBorderStyle(
                            color: colorScheme == .dark ?
                              DesignSystem.Colors.textPrimary.opacity(DesignSystem.Opacity.light + 0.1) :
                              DesignSystem.Colors.textPrimary.opacity(DesignSystem.Opacity.light),
                            width: DesignSystem.Layout.defaultStrokeWidth
                        )
                    )
                    .markdownTableBackgroundStyle(
                        .alternatingRows(
                            colorScheme == .dark ?
                              DesignSystem.Colors.textPrimary.opacity(DesignSystem.Opacity.ultraLight - 0.03) :
                              DesignSystem.Colors.textPrimary.opacity(DesignSystem.Opacity.ultraLight / 3),
                            DesignSystem.Colors.clear,
                            header: colorScheme == .dark ?
                              DesignSystem.Colors.textPrimary.opacity(DesignSystem.Opacity.ultraLight) :
                              DesignSystem.Colors.textPrimary.opacity(DesignSystem.Opacity.ultraLight - 0.03)
                        )
                    )
            }
            .link {
                let linkColor = role == .user ?
                                (colorScheme == .dark ? DesignSystem.Colors.info.opacity(DesignSystem.Opacity.high + 0.2) : DesignSystem.Colors.info) :
                                (colorScheme == .dark ? Color.cyan.opacity(DesignSystem.Opacity.high + 0.2) : Color.cyan)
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
                    .background(colorScheme == .dark ?
                      DesignSystem.Colors.textPrimary.opacity(DesignSystem.Opacity.light + 0.1) :
                      DesignSystem.Colors.textPrimary.opacity(DesignSystem.Opacity.light))
                    .markdownMargin(top: .em(1), bottom: .em(1))
            }
            .taskListMarker { configuration in
                let color = role == .user ?
                          (colorScheme == .dark ? DesignSystem.Colors.info.opacity(DesignSystem.Opacity.high + 0.2) : DesignSystem.Colors.info) :
                          (colorScheme == .dark ? DesignSystem.Colors.textTertiary.opacity(DesignSystem.Opacity.high + 0.2) : DesignSystem.Colors.textTertiary)
                Image(systemName: configuration.isCompleted ? "checkmark.square.fill" : "square")
                    .foregroundColor(color)
                    .imageScale(.small)
                    .relativeFrame(minWidth: .em(1.5), alignment: .trailing)
            }
            .strong {
                FontWeight(.bold)
                if role == .user && colorScheme == .dark {
                    ForegroundColor(DesignSystem.Colors.textPrimary)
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
                withAnimation(.easeInOut(duration: DesignSystem.Duration.fast.rawValue)) {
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
