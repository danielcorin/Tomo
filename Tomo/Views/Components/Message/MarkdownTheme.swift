//
//  MarkdownTheme.swift
//  Tomo
//
//  Created by AI on 4/16/25.
//

import MarkdownUI
import SwiftUI

struct MarkdownThemeBuilder {
    static func theme(for role: MessageRole, colorScheme: ColorScheme) -> Theme {
        let baseTheme = Theme.gitHub

        return baseTheme
            .text {
                FontSize(.em(1.0))
            }
            .code {
                FontFamilyVariant(.monospaced)
                FontSize(.em(1.0))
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

                    ScrollView(.horizontal, showsIndicators: false) {
                        HighlightedCodeBlockContent(
                            codeText: codeText,
                            language: language,
                            colorScheme: colorScheme,
                            configuration: configuration
                        )
                        .frame(maxWidth: .infinity, alignment: .leading)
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
