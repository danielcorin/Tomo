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
        HStack {
            TextField("Type a message...", text: $viewModel.newMessageText, axis: .vertical)
                .textFieldStyle(RoundedBorderTextFieldStyle())
                .focused($isFocused)
                .lineLimit(1...5)
                .submitLabel(.send)
                .onSubmit {
                    sendMessage()
                }
                .padding(.trailing, 4)

            Button(action: sendMessage) {
                Image(systemName: "arrow.up.circle.fill")
                    .foregroundColor(.gray)
                    .font(.title2)
            }
            .buttonStyle(.plain)
            .disabled(viewModel.newMessageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || viewModel.isProcessing)
        }
        .padding(10)
        .background(colorScheme == .dark ? Color.black.opacity(0.3) : Color.white.opacity(0.3))
    }

    private func sendMessage() {
        viewModel.sendMessage()
    }
}

#Preview {
    ChatInputView(viewModel: ChatViewModel())
        .padding()
}
