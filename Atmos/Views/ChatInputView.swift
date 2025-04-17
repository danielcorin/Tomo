//
//  ChatInputView.swift
//  Atmos
//
//  Created by AI on 4/15/25.
//

import SwiftUI

struct ChatInputView: View {
    @ObservedObject var viewModel: ChatViewModel
    @FocusState private var isFocused: Bool
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(alignment: .lastTextBaseline, spacing: 8) {
            TextEditor(text: $viewModel.newMessageText)
                .font(.body)
                .frame(minHeight: 16, maxHeight: 100)
                .textFieldStyle(.plain)
                .scrollContentBackground(.hidden)
                .padding(.vertical, 6)
                .padding(.horizontal, 10)
                .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.gray.opacity(0.2), lineWidth: 1)
                )
                .fixedSize(horizontal: false, vertical: true)
                .scrollIndicators(.hidden)
                .focused($isFocused)
                .onKeyPress(keys: [.return], action: { press in
                    if press.modifiers.contains(.shift) {
                        // Allow default behavior (new line) for Shift+Enter
                        return .ignored
                    } else {
                        // Handle Enter press (send message)
                        if !viewModel.newMessageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !viewModel.isProcessing {
                            Task {
                                sendMessage()
                            }
                        }
                        return .handled // Prevent adding a new line
                    }
                })

            if viewModel.isProcessing {
                Button(action: stopResponse) {
                    Image(systemName: "stop.circle.fill")
                        .foregroundColor(Color.red)
                        .font(.title2)
                }
                .buttonStyle(.plain)
            } else {
                Button(action: sendMessage) {
                    Image(systemName: "arrow.up.circle.fill")
                        .foregroundColor(Color.gray)
                        .font(.title2)
                }
                .buttonStyle(.plain)
                .disabled(viewModel.newMessageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
    }

    private func sendMessage() {
        viewModel.sendMessage()
    }

    private func stopResponse() {
        viewModel.truncateResponse()
    }
}

#Preview {
    ChatInputView(viewModel: ChatViewModel())
        .padding()
}
