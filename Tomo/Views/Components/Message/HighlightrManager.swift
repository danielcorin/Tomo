//
//  HighlightrManager.swift
//  Tomo
//
//  Created by AI on 4/16/25.
//

import Highlightr
import SwiftUI

// Shared highlighter instance to avoid recreation
class HighlightrManager {
    static let shared = HighlightrManager()
    private var highlightr: Highlightr?
    private var currentTheme: String = ""

    func getHighlightr(theme: String, colorScheme: ColorScheme) -> Highlightr? {
        if highlightr == nil {
            highlightr = Highlightr()
            // Set a smaller font for code blocks
            highlightr?.theme.codeFont = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        }

        // Map theme names to their light/dark variants
        let fullThemeName = getFullThemeName(theme: theme, isDark: colorScheme == .dark)

        if currentTheme != fullThemeName, let highlightr = highlightr {
            highlightr.setTheme(to: fullThemeName)
            // Re-apply the font after theme change
            highlightr.theme.codeFont = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
            currentTheme = fullThemeName
        }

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
            // Fallback to atom-one if unknown theme
            return isDark ? "atom-one-dark" : "atom-one-light"
        }
    }
}