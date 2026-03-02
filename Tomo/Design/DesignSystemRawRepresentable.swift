import SwiftUI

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
