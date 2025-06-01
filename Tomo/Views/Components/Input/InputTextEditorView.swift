//
//  InputTextEditorView.swift
//  Tomo
//
//  Created by AI on 4/15/25.
//

import SwiftUI
import UniformTypeIdentifiers

struct InputTextEditorView: View {
    @Binding var text: String
    @FocusState.Binding var isFocused: Bool
    var isProcessing: Bool
    var isDisabled: Bool = false
    var onSend: () -> Void
    var onPaste: (() -> Bool)? = nil
    var onCopyLastMessage: (() -> Void)? = nil
    var trailingPadding: CGFloat
    var hasImages: Bool = false
    var placeholder: String = "Type a message..."

    private var shouldShowScrollIndicators: Bool {
        !text.isEmpty && text.components(separatedBy: .newlines).count > 6
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if text.isEmpty {
                Text(isDisabled ? "Configure a provider to start chatting" : placeholder)
                    .foregroundColor(DesignSystem.Colors.textTertiary)
                    .font(DesignSystem.Typography.body)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .paddingVertical(DesignSystem.Spacing.base)
                    .paddingHorizontal(DesignSystem.Spacing.xs)
                    .padding(.leading, DesignSystem.Spacing.xs.rawValue)
                    .padding(.trailing, trailingPadding)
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
                .scrollDisabled(text.isEmpty)
                .scrollIndicators(shouldShowScrollIndicators ? .automatic : .never)
                .focused($isFocused)
                .disabled(isDisabled)
                .onKeyPress(keys: [.return], action: { press in
                    if isDisabled {
                        return .handled
                    }

                    if press.modifiers.contains(.shift) {
                        return .ignored
                    } else {
                        if (!text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || hasImages) && !isProcessing {
                            onSend()
                        }
                        return .handled
                    }
                })
                .onKeyPress(keys: ["v"], action: { press in
                    if isDisabled {
                        return .handled
                    }

                    if press.modifiers.contains(.command) {
                        if let onPaste = onPaste, onPaste() {
                            return .handled
                        }
                    }
                    return .ignored
                })
                .onKeyPress(keys: ["c"], action: { press in
                    if isDisabled {
                        return .handled
                    }

                    if press.modifiers.contains(.command) {
                        // Only handle Command+C if the text field is empty and focused
                        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && isFocused {
                            if let onCopyLastMessage = onCopyLastMessage {
                                onCopyLastMessage()
                                return .handled
                            }
                        }
                    }
                    return .ignored
                })
        }
    }
}

#Preview {
    struct PreviewWrapper: View {
        @State private var text = ""
        @FocusState private var isFocused: Bool

        var body: some View {
            InputTextEditorView(
                text: $text,
                isFocused: $isFocused,
                isProcessing: false,
                onSend: {},
                trailingPadding: 56
            )
            .padding()
        }
    }

    return PreviewWrapper()
}
