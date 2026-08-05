//
//  ImageMenuButtonView.swift
//  Tomo
//

import SwiftUI

struct ImageMenuButtonView: View {
    var onSelectImage: () -> Void
    @State private var isHovering = false

    var body: some View {
        // The ⇧⌘P shortcut is registered app-wide in TomoApp's menu commands
        Button(action: onSelectImage) {
            Image(systemName: "plus")
                .foregroundColor(DesignSystem.Colors.textPrimary)
                .font(.system(size: DesignSystem.Size.iconMedium))
                .frame(width: DesignSystem.Size.buttonControl, height: DesignSystem.Size.buttonControl)
                .background(isHovering ? DesignSystem.Colors.border : DesignSystem.Colors.background)
                .cornerRadius(DesignSystem.Radius.medium.value)
        }
        .buttonStyle(.plain)
        .withHoverEffectAndCursor($isHovering)
        .animate(DesignSystem.Duration.hover, value: isHovering)
        .help("Add image (⇧⌘P)")
        .accessibilityLabel("Add image")
    }
}

#Preview {
    ImageMenuButtonView(onSelectImage: {})
        .padding()
}
