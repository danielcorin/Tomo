//
//  DesignSystem.swift
//  Tomo
//
//  Created by AI on 4/15/25.
//

import SwiftUI

/// Design system for Tomo app
/// Contains centralized constants for spacing, colors, typography, and other UI elements
enum DesignSystem {
    // MARK: - Spacing

    enum Spacing {
        // One spacing
        case one
        /// Tiny spacing (2pt)
        case tiny
        /// Extra small spacing (4pt)
        case xs
        /// Small spacing (6pt)
        case small
        /// Base spacing (8pt)
        case base
        /// Medium spacing (10pt)
        case medium
        /// Default spacing (12pt)
        case standard
        /// Large spacing (16pt)
        case large
        /// Extra large spacing (24pt)
        case xl
        /// Double extra large spacing (32pt)
        case xxl

        /// Returns the raw CGFloat value
        var value: CGFloat {
            switch self {
            case .one: return 1
            case .tiny: return 2
            case .xs: return 4
            case .small: return 6
            case .base: return 8
            case .medium: return 10
            case .standard: return 12
            case .large: return 16
            case .xl: return 24
            case .xxl: return 32
            }
        }
    }

    // MARK: - Radius

    enum Radius {
        /// Small corner radius (4pt)
        case small
        /// Base corner radius (6pt)
        case base
        /// Medium corner radius (8pt)
        case medium
        /// Large corner radius (12pt)
        case large
        /// Extra large corner radius (16pt)
        case xl
        /// Pill shape (fully rounded)
        case pill

        /// Returns the raw CGFloat value
        var value: CGFloat {
            switch self {
            case .small: return 4
            case .base: return 6
            case .medium: return 8
            case .large: return 12
            case .xl: return 16
            case .pill: return 999
            }
        }
    }

    // MARK: - Opacity

    enum Opacity {
        /// Very low opacity (10%)
        static let ultraLight: Double = 0.1
        /// Low opacity (20%)
        static let light: Double = 0.2
        /// Medium opacity (50%)
        static let medium: Double = 0.5
        /// High opacity (70%)
        static let high: Double = 0.7
        /// Full opacity (100%)
        static let full: Double = 1.0

        /// Hover background opacity for icon buttons (10%)
        static let hoverBackground: Double = 0.1
    }

    // MARK: - Size

    enum Size {
        /// Icon tiny size (8pt)
        static let iconTiny: CGFloat = 8
        /// Icon small size (10pt)
        static let iconSmall: CGFloat = 10
        /// Icon compact size (12pt) - for control buttons
        static let iconMedium: CGFloat = 12
        /// Icon medium size (16pt)
        static let iconLarge: CGFloat = 16
        /// Icon x large size (24pt)
        static let iconXLarge: CGFloat = 24

        /// Control button size (24pt)
        static let buttonControl: CGFloat = 24
        /// Icon button hover padding (4pt)
        static let iconButtonPadding: CGFloat = 4

        /// Input min height
        static let inputMinHeight: CGFloat = 16
        /// Input max height
        static let inputMaxHeight: CGFloat = 100

        /// Minimum window width
        static let minWindowWidth: CGFloat = 300
        /// Minimum window height
        static let minWindowHeight: CGFloat = 480
    }

    // MARK: - Typography

    enum Typography {
        /// Caption font style
        case caption
        /// Body font style
        case body
        /// Title font style
        case title
        /// Title 2 font style
        case title2
        /// Title 3 font style
        case title3
        /// Headline font style
        case headline
        /// Subheadline font style
        case subheadline
    }

    // MARK: - Duration

    enum Duration {
        /// Fast animation (0.1s)
        case fast
        /// Hover animation (0.15s)
        case hover
        /// Standard animation (0.25s)
        case standard
        /// Slow animation (0.5s)
        case slow
        /// Extra slow animation (0.75s)
        case extraSlow
        /// Temporary notification display (1.5s)
        case notification

        /// Returns the raw Double value
        var value: Double {
            switch self {
            case .fast: return 0.1
            case .hover: return 0.15
            case .standard: return 0.25
            case .slow: return 0.5
            case .extraSlow: return 0.75
            case .notification: return 1.5
            }
        }
    }

    // MARK: - Colors

    enum Colors {
        // System color variants with semantic naming

        /// Primary text color (adapts to light/dark mode)
        static let textPrimary = Color.primary
        /// Secondary text color (adapts to light/dark mode)
        static let textSecondary = Color.secondary
        /// Tertiary text color (adapts to light/dark mode)
        static let textTertiary = Color.secondary.opacity(0.6)

        /// Primary accent color
        static let accent = Color.accentColor
        /// Success color
        static let success = Color.green
        /// Warning color
        static let warning = Color.orange
        /// Error color
        static let error = Color.red
        /// Information color
        static let info = Color.blue

        /// Border color (adapts to light/dark mode)
        static var border: Color {
            Color.gray.opacity(Opacity.light)
        }

        /// Background color for elements (adapts to light/dark mode)
        static var background: Color {
            Color.gray.opacity(Opacity.ultraLight)
        }

        /// Clear color for transparent elements
        static let clear = Color.clear

        /// Destructive action color (red)
        static let destructive = Color.red
        /// Success state color (green)
        static let successState = Color.green
    }

    // MARK: - Layout

    enum Layout {
        /// Default stroke width for borders
        static let defaultStrokeWidth: CGFloat = 1
        /// Highlighted stroke width for borders
        static let highlightedStrokeWidth: CGFloat = 2
    }
}
