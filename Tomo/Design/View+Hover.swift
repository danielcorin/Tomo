import SwiftUI

extension View {
    func withHoverEffect(_ isHovered: Binding<Bool>) -> some View {
        onHover { hovering in
            isHovered.wrappedValue = hovering
        }
    }

    func withHoverEffectAndCursor(_ isHovered: Binding<Bool>, isEnabled: Bool = true) -> some View {
        modifier(HoverCursorModifier(isHovered: isHovered, isEnabled: isEnabled))
    }
}

struct HoverCursorModifier: ViewModifier {
    @Binding var isHovered: Bool
    let isEnabled: Bool
    // Tracked so the pushed cursor is always balanced by a pop, even when the
    // view disappears mid-hover (e.g. removing an attachment while hovering it).
    @State private var didPushCursor = false

    func body(content: Content) -> some View {
        content
            .onHover { hovering in
                setCursorPushed(hovering && isEnabled)
                isHovered = hovering && isEnabled
            }
            .onChange(of: isEnabled) { _, enabled in
                if !enabled {
                    setCursorPushed(false)
                    isHovered = false
                }
            }
            .onDisappear {
                setCursorPushed(false)
            }
    }

    private func setCursorPushed(_ pushed: Bool) {
        guard pushed != didPushCursor else { return }
        if pushed {
            NSCursor.pointingHand.push()
        } else {
            NSCursor.pop()
        }
        didPushCursor = pushed
    }
}
