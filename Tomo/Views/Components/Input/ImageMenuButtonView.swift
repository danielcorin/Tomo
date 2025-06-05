//
//  ImageMenuButtonView.swift
//  Tomo
//
//  Created by AI on 4/15/25.
//

import SwiftUI
import UniformTypeIdentifiers

struct ImageMenuButtonView: View {
    var onSelectImage: () -> Void
    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovering = false

    var body: some View {
        Menu {
            Button(action: onSelectImage) {
                Label("Add File", systemImage: "plus")
            }
            .keyboardShortcut("p", modifiers: [.command, .shift])
        } label: {
            Image(systemName: "plus")
                .foregroundColor(colorScheme == .dark ? DesignSystem.Colors.textPrimary : DesignSystem.Colors.textPrimary)
                .font(.system(size: DesignSystem.Size.iconMedium))
                .frame(width: DesignSystem.Size.buttonControl, height: DesignSystem.Size.buttonControl)
                .background(DesignSystem.Colors.background)
                .cornerRadius(DesignSystem.Radius.medium.value)
        }
        .buttonStyle(.plain)
        .withHoverEffectAndCursor($isHovering)
        .help("Add image (⇧⌘P)")
    }
}

#Preview {
    ImageMenuButtonView(onSelectImage: {})
        .padding()
}
