//
//  MessageView.swift
//  Atmos
//
//  Created by AI on 4/15/25.
//

import SwiftUI

struct MessageView: View {
    let message: Message
    @EnvironmentObject private var chatViewModel: ChatViewModel
    @State private var isHovered = false
    @State private var showCopied = false
    @State private var isCopyButtonHovered = false
    @State private var isReloadButtonHovered = false
    @State private var isTrashButtonHovered = false
    @State private var showDeleteConfirmation = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Text(message.role == .user ? "User" : message.modelName.isEmpty ? "Assistant" : message.modelName)
                    .font(.caption)
                    .foregroundColor(.secondary)

                Spacer()

                // Delete button
                ZStack {
                    Color.clear
                        .frame(width: 16, height: 16)

                    if isHovered && !chatViewModel.isProcessing {
                        Button {
                            if !showDeleteConfirmation {
                                // First click - show confirmation
                                showDeleteConfirmation = true
                            } else {
                                // Second click - delete message pair
                                chatViewModel.deleteMessagePair(messageId: message.id)
                                showDeleteConfirmation = false
                            }
                        } label: {
                            Image(systemName: showDeleteConfirmation ? "checkmark" : "trash")
                                .font(.system(size: 10))
                                .foregroundColor(showDeleteConfirmation ? .red : .secondary.opacity(0.7))
                                .opacity(isTrashButtonHovered ? 1.0 : 0.7)
                        }
                        .buttonStyle(PlainButtonStyle())
                        .transition(.opacity)
                        .help(showDeleteConfirmation ? "Confirm deletion" : "Delete message")
                        .onHover { hovering in
                            isTrashButtonHovered = hovering
                        }
                    }
                }

                // Fixed-width container for copy button that's always present
                ZStack {
                    Color.clear
                        .frame(width: 16, height: 16)

                    if isHovered && !message.content.isEmpty {
                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(message.content, forType: .string)

                            // Show copied indicator
                            showCopied = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                                showCopied = false
                            }
                        } label: {
                            Image(systemName: showCopied ? "checkmark" : "doc.on.doc")
                                .font(.system(size: 10))
                                .foregroundColor(.secondary.opacity(0.7))
                                .opacity(isCopyButtonHovered ? 1.0 : 0.7)
                        }
                        .buttonStyle(PlainButtonStyle())
                        .transition(.opacity)
                        .onHover { hovering in
                            isCopyButtonHovered = hovering
                        }
                    }
                }

                // Reload button for assistant messages only
                if message.role == .assistant {
                    ZStack {
                        Color.clear
                            .frame(width: 16, height: 16)

                        if isHovered && !chatViewModel.isProcessing {
                            Button {
                                chatViewModel.regenerateResponse(forMessageId: message.id)
                            } label: {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 10))
                                    .foregroundColor(.secondary.opacity(0.7))
                                    .opacity(isReloadButtonHovered ? 1.0 : 0.7)
                            }
                            .buttonStyle(PlainButtonStyle())
                            .transition(.opacity)
                            .help("Regenerate response")
                            .onHover { hovering in
                                isReloadButtonHovered = hovering
                            }
                        }
                    }
                }

                if message.wasTruncated {
                    HStack(spacing: 4) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundColor(.orange)
                            .font(.caption)

                        Text("Truncated")
                            .font(.caption)
                            .foregroundColor(.orange)
                    }
                }

                // Error indicator
                if let errorMessage = message.error {
                    HStack(spacing: 4) {
                        Image(systemName: "exclamationmark.circle.fill")
                            .foregroundColor(.red)
                            .font(.caption)

                        Text("Error")
                            .font(.caption)
                            .foregroundColor(.red)
                    }
                    .help(errorMessage)
                }
            }
            .padding(.horizontal, 10)
            .padding(.top, 10)

            if message.role == .assistant && message.content.isEmpty && chatViewModel.isProcessing {
                // Show typing indicator when assistant message is empty and we're processing
                TypingIndicator()
                    .padding(.horizontal, 10)
                    .padding(.vertical, -1)
            } else {
                Text(message.content)
                    .padding(.horizontal, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            // Display images if present
            if !message.images.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(message.images.enumerated()), id: \.element) { _, image in
                            ImageThumbnail(image: image)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                }
            }

            Spacer(minLength: 10)
        }
        .background(
            message.error != nil ?
                Color.red.opacity(0.05) :
                (message.role == .user ? Color.blue.opacity(0.2) : Color.gray.opacity(0.1))
        )
        .overlay(
            message.error != nil ?
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.red.opacity(0.3), lineWidth: 1) :
                nil
        )
        .cornerRadius(12)
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.2)) {
                isHovered = hovering

                // Reset delete confirmation if mouse leaves the message
                if !hovering {
                    showDeleteConfirmation = false
                }
            }
        }
    }
}

struct ImageThumbnail: View {
    let image: NSImage
    @State private var showPreview = false

    var body: some View {
        Image(nsImage: image)
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(height: 150)
            .cornerRadius(8)
            .onTapGesture {
                showPreview = true
            }
            .popover(isPresented: $showPreview, arrowEdge: .bottom) {
                ImagePreviewPopover(image: image)
            }
    }
}

#Preview {
    VStack(spacing: 16) {
        MessageView(message: Message(role: .user, content: "What's the best way to learn programming?"))
        MessageView(message: Message(role: .assistant, content: "The best way to learn programming is by building projects that interest you. Start small, be consistent, and don't be afraid to make mistakes. Reading documentation and tutorials is helpful, but nothing beats hands-on experience.", modelName: "claude-3-7-sonnet-latest"))
        MessageView(message: Message(role: .user, content: "How much time should I spend coding each day?"))
        MessageView(message: Message(role: .assistant, content: "Even 30 minutes of focused coding daily is better than occasional marathon sessions. Consistency is key. As you build the habit, you can gradually increase your time.", wasTruncated: true, modelName: "claude-3-7-sonnet-latest"))

        // Sample message with error
        MessageView(message: Message(
            role: .assistant,
            content: "Error: Failed to connect to OpenAI API",
            modelName: "claude-3-7-sonnet-latest",
            error: "Rate limit exceeded. Please try again later."
        ))

        // Sample message with images
        let messageWithImages = Message(
            role: .user,
            content: "Check out these images!",
            images: [NSImage(systemSymbolName: "photo", accessibilityDescription: nil)!]
        )
        MessageView(message: messageWithImages)
    }
    .padding()
    .environmentObject(ChatViewModel())
}
