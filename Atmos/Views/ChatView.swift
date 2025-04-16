//
//  ChatView.swift
//  Atmos
//
//  Created by AI on 4/15/25.
//

import SwiftUI

struct ChatView: View {
    @ObservedObject var viewModel: ChatViewModel
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 0) {
            // Messages
            ScrollViewReader { scrollProxy in
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(viewModel.messages) { message in
                            MessageView(message: message)
                                .id(message.id)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.bottom, 10)
                    .padding(.top, 10)
                }
                .scrollContentBackground(.hidden)
                .background(colorScheme == .dark ? Color.black.opacity(0.3) : Color.white.opacity(0.3))
                .onChange(of: viewModel.messages.count) { _ in
                    if let lastMessage = viewModel.messages.last {
                        withAnimation {
                            scrollProxy.scrollTo(lastMessage.id, anchor: .bottom)
                        }
                    }
                }
            }

            // Input field
            ChatInputView(viewModel: viewModel)
        }
        .ignoresSafeArea(.all, edges: .top)
    }
}

#Preview {
    ChatView(viewModel: ChatViewModel())
}
