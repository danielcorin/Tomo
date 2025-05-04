import SwiftUI

struct HoverEffectModifier: ViewModifier {
    @State private var isHovered = false

    func body(content: Content) -> some View {
        content
            .opacity(isHovered ? DesignSystem.Opacity.full : DesignSystem.Opacity.medium)
            .scaleEffect(isHovered ? 1.05 : 1.0)
            .animation(.easeInOut(duration: DesignSystem.Duration.fast.rawValue), value: isHovered)
            .onHover { hovering in
                isHovered = hovering
            }
    }
}
