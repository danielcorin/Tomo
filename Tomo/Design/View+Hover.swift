import SwiftUI

extension View {
    func withHoverEffect(_ isHovered: Binding<Bool>) -> some View {
        onHover { hovering in
            isHovered.wrappedValue = hovering
        }
    }

    func withHoverEffectAndCursor(_ isHovered: Binding<Bool>) -> some View {
        onHover { hovering in
            if hovering {
                NSCursor.pointingHand.push()
            } else {
                NSCursor.pop()
            }
            isHovered.wrappedValue = hovering
        }
    }
}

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
