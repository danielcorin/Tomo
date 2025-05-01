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
    @EnvironmentObject private var appState: AppState
    @State private var lastMessageId: UUID?

    var body: some View {
        ZStack {
            // Background that covers the entire view
            (colorScheme == .dark ? Color.black.opacity(0.3) : Color.white.opacity(0.3))
                .ignoresSafeArea()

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
                            VStack(spacing: 10) {
                                ForEach(viewModel.messages) { message in
                                    MessageView(message: message)
                                        .id(message.id)
                                        .environmentObject(viewModel)
                                }
                                Color.clear
                                    .frame(height: 1)
                                    .id("bottomAnchor")
                            }
                            .padding(.horizontal, 10)
                            .padding(.bottom, 10)
                            .padding(.top, 10)
                            .onChange(of: viewModel.messages.count) { oldVal, newVal in
                                if let lastMessage = viewModel.messages.last {
                                    // Only scroll when a new message is added
                                    if lastMessage.id != lastMessageId {
                                        lastMessageId = lastMessage.id
                                        withAnimation {
                                            scrollProxy.scrollTo("bottomAnchor", anchor: .bottom)
                                        }
                                    }
                                }
                            }
                            // This ensures scroll position is correctly set when view appears
                            .onAppear {
                                if !viewModel.messages.isEmpty {
                                    DispatchQueue.main.async {
                                        withAnimation {
                                            scrollProxy.scrollTo("bottomAnchor", anchor: .bottom)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .scrollContentBackground(.hidden)
                }

                // Input field
                ChatInputView(viewModel: viewModel)
                    .environmentObject(appState)
                    .padding(.bottom, 1)
                    .padding(.horizontal, 1)
                    .animation(.easeInOut(duration: 0.2), value: viewModel.isProcessing)
            }
        }
        .ignoresSafeArea(.all, edges: .top)
    }
}

#Preview {
    ChatView(viewModel: ChatViewModel())
        .environmentObject(AppState())
}
