import SwiftUI

extension View {
    func cornerRadius(_ radius: DesignSystem.Radius) -> some View {
        cornerRadius(radius.rawValue)
    }

    func font(_ style: DesignSystem.Typography) -> some View {
        font(style.value)
    }

    func animate<V: Equatable>(_ duration: DesignSystem.Duration, value: V) -> some View {
        animation(.easeInOut(duration: duration.rawValue), value: value)
    }

    func asIconButton(
        isHovered: Bool,
        isActive: Bool = false,
        tint: Color? = nil
    ) -> some View {
        let baseColor = tint ?? DesignSystem.Colors.textSecondary
        let activeColor = tint ?? DesignSystem.Colors.accent

        return foregroundColor(isActive ? activeColor : baseColor.opacity(DesignSystem.Opacity.high))
            .opacity(isHovered ? DesignSystem.Opacity.full : DesignSystem.Opacity.high)
    }

    func asButtonContainer() -> some View {
        buttonStyle(PlainButtonStyle())
            .transition(.opacity)
    }

    func asIconButtonFrame() -> some View {
        frame(width: DesignSystem.Size.iconLarge, height: DesignSystem.Size.iconLarge)
    }
}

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
