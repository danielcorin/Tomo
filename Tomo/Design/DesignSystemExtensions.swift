//
//  DesignSystemExtensions.swift
//  Tomo
//
//  Created by AI on 4/15/25.
//

import SwiftUI

// MARK: - View Extensions
extension View {

    // MARK: - Padding

    /// Applies uniform padding of the specified size
    /// - Parameter size: The padding size from DesignSystem.Spacing
    /// - Returns: A view with the specified padding
    func padding(_ size: DesignSystem.Spacing) -> some View {
        padding(size.rawValue)
    }

    /// Applies horizontal padding of the specified size
    /// - Parameter size: The padding size from DesignSystem.Spacing
    /// - Returns: A view with the specified horizontal padding
    func paddingHorizontal(_ size: DesignSystem.Spacing) -> some View {
        padding(.horizontal, size.rawValue)
    }

    /// Applies vertical padding of the specified size
    /// - Parameter size: The padding size from DesignSystem.Spacing
    /// - Returns: A view with the specified vertical padding
    func paddingVertical(_ size: DesignSystem.Spacing) -> some View {
        padding(.vertical, size.rawValue)
    }

    // MARK: - Clipping & Shape

    /// Applies corner radius from the design system
    /// - Parameter radius: The corner radius from DesignSystem.Radius
    /// - Returns: A view with the specified corner radius
    func cornerRadius(_ radius: DesignSystem.Radius) -> some View {
        cornerRadius(radius.rawValue)
    }

    // MARK: - Typography

    /// Applies typography style from the design system
    /// - Parameter style: The typography style from DesignSystem.Typography
    /// - Returns: A view with the specified font
    func font(_ style: DesignSystem.Typography) -> some View {
        font(style.value)
    }

    // MARK: - Animation

    /// Applies animation with duration from the design system
    /// - Parameters:
    ///   - duration: The animation duration from DesignSystem.Duration
    ///   - value: The value to animate changes of
    /// - Returns: A view with the specified animation
    func animate<V: Equatable>(_ duration: DesignSystem.Duration, value: V) -> some View {
        animation(.easeInOut(duration: duration.rawValue), value: value)
    }

    // MARK: - Button Styling

    /// Applies a standardized button style for icon buttons in the design system
    /// - Parameters:
    ///   - isHovered: Boolean indicating if the button is being hovered
    ///   - isActive: Boolean indicating if the button is in an active state
    ///   - tint: Optional custom tint color
    /// - Returns: A view with the standardized button styling
    func asIconButton(
        isHovered: Bool,
        isActive: Bool = false,
        tint: Color? = nil
    ) -> some View {
        let baseColor = tint ?? DesignSystem.Colors.textSecondary
        let activeColor = tint ?? DesignSystem.Colors.accent

        return self
            .foregroundColor(isActive ? activeColor : baseColor.opacity(DesignSystem.Opacity.high))
            .opacity(isHovered ? DesignSystem.Opacity.full : DesignSystem.Opacity.high)
    }

    /// Adds a standard hover effect to any view
    /// - Parameter isHovered: Binding to a boolean that tracks hover state
    /// - Returns: A view with hover tracking capabilities
    func withHoverEffect(_ isHovered: Binding<Bool>) -> some View {
        self.onHover { hovering in
            isHovered.wrappedValue = hovering
        }
    }

    /// Adds a standard hover effect with pointer cursor to any view
    /// - Parameter isHovered: Binding to a boolean that tracks hover state
    /// - Returns: A view with hover tracking capabilities and pointer cursor
    func withHoverEffectAndCursor(_ isHovered: Binding<Bool>) -> some View {
        self.onHover { hovering in
            if hovering {
                NSCursor.pointingHand.push()
            } else {
                NSCursor.pop()
            }
            isHovered.wrappedValue = hovering
        }
    }

    /// Adds standard button container styling
    /// - Returns: A view with standard button container styling
    func asButtonContainer() -> some View {
        self
            .buttonStyle(PlainButtonStyle())
            .transition(.opacity)
    }

    /// Applies a standardized frame for icon buttons
    /// - Returns: A view with a standardized frame
    func asIconButtonFrame() -> some View {
        self.frame(width: DesignSystem.Size.iconLarge, height: DesignSystem.Size.iconLarge)
    }
}

// MARK: - System Image Extension

/// Simplifies creating system images with design system styling
struct SystemImage: View {
    let name: String
    let size: CGFloat
    let color: Color
    let opacity: Double

    init(
        _ name: String,
        size: CGFloat = DesignSystem.Size.iconLarge,
        color: Color = DesignSystem.Colors.textSecondary,
        opacity: Double = DesignSystem.Opacity.high
    ) {
        self.name = name
        self.size = size
        self.color = color
        self.opacity = opacity
    }

    var body: some View {
        Image(systemName: name)
            .font(.system(size: size))
            .foregroundColor(color)
            .opacity(opacity)
    }
}

// MARK: - Type Extensions

// Making numeric types in DesignSystem easier to use
extension DesignSystem.Spacing: RawRepresentable {
    public typealias RawValue = CGFloat

    public init?(rawValue: CGFloat) {
        switch rawValue {
        case 1: self = .one
        case 2: self = .tiny
        case 4: self = .xs
        case 6: self = .small
        case 8: self = .base
        case 10: self = .medium
        case 12: self = .standard
        case 16: self = .large
        case 24: self = .xl
        case 32: self = .xxl
        default: return nil
        }
    }

    public var rawValue: CGFloat {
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

extension DesignSystem.Radius: RawRepresentable {
    public typealias RawValue = CGFloat

    public init?(rawValue: CGFloat) {
        switch rawValue {
        case 4: self = .small
        case 6: self = .base
        case 8: self = .medium
        case 12: self = .large
        case 16: self = .xl
        case 999: self = .pill
        default: return nil
        }
    }

    public var rawValue: CGFloat {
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

extension DesignSystem.Duration: RawRepresentable {
    public typealias RawValue = Double

    public init?(rawValue: Double) {
        switch rawValue {
        case 0.1: self = .fast
        case 0.15: self = .hover
        case 0.25: self = .standard
        case 0.5: self = .slow
        case 0.75: self = .extraSlow
        case 1.5: self = .notification
        default: return nil
        }
    }

    public var rawValue: Double {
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

extension DesignSystem.Typography {
    var value: Font {
        switch self {
        case .caption: return .caption
        case .body: return .body
        case .title: return .title
        case .title2: return .title2
        case .title3: return .title3
        case .headline: return .headline
        case .subheadline: return .subheadline
        }
    }
}

// MARK: - Conditional Hover Modifier

/// A modifier that conditionally applies hover effects based on enabled state
struct ConditionalHoverModifier: ViewModifier {
    @Binding var isHovered: Bool
    let isEnabled: Bool

    func body(content: Content) -> some View {
        content
            .onHover { hovering in
                if isEnabled {
                    if hovering {
                        NSCursor.pointingHand.push()
                    } else {
                        NSCursor.pop()
                    }
                }
                isHovered = hovering && isEnabled
            }
    }
}
