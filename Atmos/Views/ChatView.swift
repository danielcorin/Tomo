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
    @State private var lastMessageId: UUID?
    @State private var isAtBottom: Bool = true

    var body: some View {
        VStack(spacing: 0) {
            // Messages
            ScrollViewReader { scrollProxy in
                ZStack(alignment: .bottom) {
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
                                        .environmentObject(viewModel)
                                }
                                Color.clear
                                    .frame(height: 1)
                                    .id("bottomAnchor")
                                    .onAppear {
                                        isAtBottom = true
                                    }
                                    .onDisappear {
                                        isAtBottom = false
                                    }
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
                                            isAtBottom = true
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
                                            isAtBottom = true
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .scrollContentBackground(.hidden)
                    .background(colorScheme == .dark ? Color.black.opacity(0.3) : Color.white.opacity(0.3))

                    if !isAtBottom && !viewModel.messages.isEmpty {
                        Button {
                            withAnimation {
                                scrollProxy.scrollTo("bottomAnchor", anchor: .bottom)
                            }
                        } label: {
                            Image(systemName: "chevron.down")
                                .font(.system(size: 16))
                                .foregroundStyle(Color.gray.opacity(0.8))
                                .frame(width: 24, height: 24)
                                .padding(8)
                                .background(
                                    Circle()
                                        .fill(colorScheme == .dark ? Color.black.opacity(0.6) : Color.white.opacity(0.7))
                                        .frame(width: 30, height: 30)
                                        .shadow(color: .black.opacity(0.1), radius: 1)
                                )
                                .contentShape(Circle())
                        }
                        .buttonStyle(PlainButtonStyle())
                        .padding(.bottom, 8)
                        .transition(.opacity)
                        .modifier(HoverEffectModifier())
                    }
                }
            }

            // Input field
            ChatInputView(viewModel: viewModel)
        }
        .ignoresSafeArea(.all, edges: .top)
        .onAppear {
            // Reset isAtBottom when view appears to prevent down arrow showing incorrectly
            if !viewModel.messages.isEmpty {
                isAtBottom = true
            }
        }
    }
}

// Custom hover effect using ViewModifier
struct HoverEffectModifier: ViewModifier {
    @State private var isHovered = false

    func body(content: Content) -> some View {
        content
            .opacity(isHovered ? 1.0 : 0.6)
            .scaleEffect(isHovered ? 1.05 : 1.0)
            .animation(.easeInOut(duration: 0.1), value: isHovered)
            .onHover { hovering in
                isHovered = hovering
            }
    }
}

#Preview {
    ChatView(viewModel: ChatViewModel())
}
