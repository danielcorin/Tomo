//
//  InputTextEditorView.swift
//  Atmos
//
//  Created by AI on 4/15/25.
//

import SwiftUI
import UniformTypeIdentifiers

struct InputTextEditorView: View {
    @Binding var text: String
    @FocusState.Binding var isFocused: Bool
    @Binding var isDropTargeted: Bool
    var isProcessing: Bool
    var onSend: () -> Void
    var onDrop: ([NSItemProvider]) -> Bool
    var trailingPadding: CGFloat
    var hasImages: Bool = false
    var placeholder: String = "Type a message..."

    var body: some View {
        ZStack(alignment: .topLeading) {
            if text.isEmpty {
                Text(placeholder)
                    .foregroundColor(.gray)
                    .font(.body)
                    .padding(.vertical, 8)
                    .padding(.horizontal, 8)
                    .padding(.leading, 6)
                    .allowsHitTesting(false)
            }

            TextEditor(text: $text)
                .font(.body)
                .frame(minHeight: 16, maxHeight: 100)
                .textFieldStyle(.plain)
                .scrollContentBackground(.hidden)
                .padding(.vertical, 8)
                .padding(.horizontal, 8)
                .padding(.trailing, trailingPadding)
                .background(Color.gray.opacity(0.15))
                .cornerRadius(0)
                .fixedSize(horizontal: false, vertical: true)
                .scrollIndicators(.hidden)
                .focused($isFocused)
                .onDrop(of: [UTType.image.identifier], isTargeted: $isDropTargeted) { providers, _ in
                    return onDrop(providers)
                }
                .onKeyPress(keys: [.return], action: { press in
                    if press.modifiers.contains(.shift) {
                        // Allow default behavior (new line) for Shift+Enter
                        return .ignored
                    } else {
                        // Handle Enter press (send message)
                        if (!text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || hasImages) && !isProcessing {
                            onSend()
                        }
                        return .handled // Prevent adding a new line
                    }
                })
        }
    }
}

#Preview {
    struct PreviewWrapper: View {
        @State private var text = ""
        @FocusState private var isFocused: Bool
        @State private var isDropTargeted = false

        var body: some View {
            InputTextEditorView(
                text: $text,
                isFocused: $isFocused,
                isDropTargeted: $isDropTargeted,
                isProcessing: false,
                onSend: {},
                onDrop: { _ in return false },
                trailingPadding: 56
            )
            .padding()
        }
    }

    return PreviewWrapper()
}
