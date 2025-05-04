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
                            VStack(spacing: DesignSystem.Spacing.large.rawValue) {
                                Spacer()

                                Image(systemName: "bubble.left.and.bubble.right")
                                    .resizable()
                                    .aspectRatio(contentMode: .fit)
                                    .frame(width: 80, height: 80)
                                    .foregroundColor(DesignSystem.Colors.textSecondary.opacity(DesignSystem.Opacity.medium))

                                Text("Start a conversation")
                                    .font(DesignSystem.Typography.title2)
                                    .bold()

                                Text("Type a message to begin chatting")
                                    .font(DesignSystem.Typography.body)
                                    .multilineTextAlignment(.center)
                                    .foregroundColor(DesignSystem.Colors.textSecondary)
                                    .padding(.horizontal, DesignSystem.Spacing.standard.rawValue)

                                Spacer()
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .padding(DesignSystem.Spacing.standard.rawValue)
                        } else {
                            VStack(spacing: DesignSystem.Spacing.base.rawValue) {
                                ForEach(viewModel.messages) { message in
                                    MessageView(message: message)
                                        .id(message.id)
                                        .environmentObject(viewModel)
                                }
                                Color.clear
                                    .frame(height: 1)
                                    .id("bottomAnchor")
                            }
                            .padding(.horizontal, DesignSystem.Spacing.base.rawValue)
                            .padding(.vertical, DesignSystem.Spacing.base.rawValue)
                            .onChange(of: viewModel.messages.count) { oldVal, newVal in
                                if let lastMessage = viewModel.messages.last {
                                    // Only scroll when a new message is added
                                    if lastMessage.id != lastMessageId {
                                        lastMessageId = lastMessage.id
                                        withAnimation(.easeInOut(duration: DesignSystem.Duration.standard.rawValue)) {
                                            scrollProxy.scrollTo("bottomAnchor", anchor: .bottom)
                                        }
                                    }
                                }
                            }
                            // This ensures scroll position is correctly set when view appears
                            .onAppear {
                                if !viewModel.messages.isEmpty {
                                    DispatchQueue.main.async {
                                        withAnimation(.easeInOut(duration: DesignSystem.Duration.standard.rawValue)) {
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
                    .padding(.bottom, DesignSystem.Spacing.small.rawValue)
                    .padding(.horizontal, DesignSystem.Spacing.small.rawValue)
                    .animation(.easeInOut(duration: DesignSystem.Duration.standard.rawValue), value: viewModel.isProcessing)
            }
        }
        .ignoresSafeArea(.all, edges: .top)
    }
}

#Preview {
    ChatView(viewModel: ChatViewModel())
        .environmentObject(AppState())
}
