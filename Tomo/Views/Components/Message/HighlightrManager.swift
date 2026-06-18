//
//  HighlightrManager.swift
//  Tomo
//
//  Created by AI on 4/16/25.
//

import Highlightr
import SwiftUI

@MainActor
class HighlightrManager {
    static let shared = HighlightrManager()
    private var instancesByTheme: [String: Highlightr] = [:]

    func highlight(_ code: String, language: String, theme: String, colorScheme: ColorScheme) -> AttributedString? {
        let fullThemeName = getFullThemeName(theme: theme, isDark: colorScheme == .dark)
        guard let highlightr = highlightr(for: fullThemeName) else { return nil }

        let highlighted = language.isEmpty
            ? highlightr.highlight(code)
            : highlightr.highlight(code, as: language)
        guard let highlighted else { return nil }

        return try? AttributedString(highlighted, including: \.appKit)
    }

    private func highlightr(for fullThemeName: String) -> Highlightr? {
        if let cached = instancesByTheme[fullThemeName] {
            return cached
        }
        guard let highlightr = Highlightr() else { return nil }
        highlightr.setTheme(to: fullThemeName)
        highlightr.theme.codeFont = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        instancesByTheme[fullThemeName] = highlightr
        return highlightr
    }

    private func getFullThemeName(theme: String, isDark: Bool) -> String {
        switch theme {
        case "atom-one":
            return isDark ? "atom-one-dark" : "atom-one-light"
        case "github":
            return isDark ? "github-dark" : "github"
        case "tomorrow":
            return isDark ? "tomorrow-night" : "tomorrow"
        case "solarized":
            return isDark ? "solarized-dark" : "solarized-light"
        case "stackoverflow":
            return isDark ? "stackoverflow-dark" : "stackoverflow-light"
        case "gradient":
            return isDark ? "gradient-dark" : "gradient-light"
        case "kimbie":
            return isDark ? "kimbie-dark" : "kimbie-light"
        case "paraiso":
            return isDark ? "paraiso-dark" : "paraiso-light"
        case "tokyo-night":
            return isDark ? "tokyo-night-dark" : "tokyo-night-light"
        case "panda-syntax":
            return isDark ? "panda-syntax-dark" : "panda-syntax-light"
        default:
            return isDark ? "atom-one-dark" : "atom-one-light"
        }
    }
}
