//
//  ImageMenuButtonView.swift
//  Atmos
//
//  Created by AI on 4/15/25.
//

import SwiftUI
import UniformTypeIdentifiers

struct ImageMenuButtonView: View {
    var onSelectImage: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Menu {
            Button(action: onSelectImage) {
                Label("Add File", systemImage: "plus")
            }
            .keyboardShortcut("p", modifiers: [.command, .shift])
        } label: {
            Image(systemName: "plus")
                .foregroundColor(colorScheme == .dark ? Color.white : Color.black)
                .font(.system(size: 12))
                .frame(width: 24, height: 24)
                .background(Color.gray.opacity(0.2))
                .cornerRadius(8)
        }
        .buttonStyle(.plain)
        .help("Add image (⇧⌘P)")
    }
}

#Preview {
    ImageMenuButtonView(onSelectImage: {})
        .padding()
}
