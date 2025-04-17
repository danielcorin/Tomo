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
                    // Empty state placeholder
                    if viewModel.messages.isEmpty {
                        VStack(spacing: 20) {
                            Spacer()

                            Image(systemName: "bubble.left.and.bubble.right")
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: 80, height: 80)
                                .foregroundColor(.secondary.opacity(0.7))

                            Text("Start a conversation")
                                .font(.title2)
                                .bold()

                            Text("Type a message to begin chatting")
                                .font(.body)
                                .multilineTextAlignment(.center)
                                .foregroundColor(.secondary)
                                .padding(.horizontal)

                            Spacer()
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding()
                    } else {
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
                }
                .scrollContentBackground(.hidden)
                .background(colorScheme == .dark ? Color.black.opacity(0.3) : Color.white.opacity(0.3))
                .onChange(of: viewModel.messages) { _ in
                    if let lastMessage = viewModel.messages.last {
                        withAnimation {
                            scrollProxy.scrollTo(lastMessage.id, anchor: .bottom)
                        }
                    }
                }
                .onChange(of: viewModel.messages.last?.content) { _ in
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
