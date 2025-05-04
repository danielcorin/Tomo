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
                    .foregroundColor(DesignSystem.Colors.textTertiary)
                    .font(DesignSystem.Typography.body)
                    .paddingVertical(DesignSystem.Spacing.base)
                    .paddingHorizontal(DesignSystem.Spacing.xs)
                    .padding(.leading, DesignSystem.Spacing.xs.rawValue)
                    .allowsHitTesting(false)
            }

            TextEditor(text: $text)
                .font(DesignSystem.Typography.body)
                .frame(minHeight: DesignSystem.Size.inputMinHeight, maxHeight: DesignSystem.Size.inputMaxHeight)
                .textFieldStyle(.plain)
                .scrollContentBackground(.hidden)
                .paddingVertical(DesignSystem.Spacing.base)
                .paddingHorizontal(DesignSystem.Spacing.xs)
                .padding(.trailing, trailingPadding)
                .background(DesignSystem.Colors.background)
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
