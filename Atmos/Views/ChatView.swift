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
    @State private var isAtBottom = true
    @State private var lastMessageId: UUID?

    var body: some View {
        VStack(spacing: 0) {
            // Messages
            ScrollViewReader { scrollProxy in
                ZStack(alignment: .bottomTrailing) {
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
                            .onChange(of: viewModel.messages.count) { _ in
                                if let lastMessage = viewModel.messages.last {
                                    // Only scroll when a new message is added
                                    if lastMessage.id != lastMessageId {
                                        lastMessageId = lastMessage.id
                                        withAnimation {
                                            scrollProxy.scrollTo(lastMessage.id, anchor: .bottom)
                                        }
                                        isAtBottom = true
                                    }
                                }
                            }
                        }
                    }
                    .scrollContentBackground(.hidden)
                    .background(colorScheme == .dark ? Color.black.opacity(0.3) : Color.white.opacity(0.3))
                    .background(
                        GeometryReader { geometry in
                            Color.clear.preference(
                                key: ScrollOffsetPreferenceKey.self,
                                value: geometry.frame(in: .named("scrollView")).minY
                            )
                        }
                    )
                    .coordinateSpace(name: "scrollView")
                    .onPreferenceChange(ScrollOffsetPreferenceKey.self) { offset in
                        isAtBottom = offset <= 0
                    }

                    // Scroll to bottom button
                    Button(action: {
                        if let lastMessage = viewModel.messages.last {
                            withAnimation {
                                scrollProxy.scrollTo(lastMessage.id, anchor: .bottom)
                            }
                            isAtBottom = true
                        }
                    }) {
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.title)
                            .foregroundStyle(.secondary)
                            .padding()
                            .background(.ultraThinMaterial)
                            .clipShape(Circle())
                            .shadow(radius: 2)
                    }
                    .padding(.bottom, 8)
                    .padding(.trailing, 8)
                    .opacity(isAtBottom ? 0 : 1)
                    .animation(.easeInOut(duration: 0.2), value: isAtBottom)
                }
            }

            // Input field
            ChatInputView(viewModel: viewModel)
        }
        .ignoresSafeArea(.all, edges: .top)
    }
}


struct ScrollOffsetPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

#Preview {
    ChatView(viewModel: ChatViewModel())
}
