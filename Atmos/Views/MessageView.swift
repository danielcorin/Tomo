//
//  MessageView.swift
//  Atmos
//
//  Created by AI on 4/15/25.
//

import SwiftUI

struct MessageView: View {
    let message: Message
    @State private var isCopied = false
    @State private var isHovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(message.role == .user ? "User" : message.modelName.isEmpty ? "Assistant" : message.modelName)
                    .font(.caption)
                    .foregroundColor(.secondary)

                Spacer()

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

                Button(action: {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(message.content, forType: .string)
                    isCopied = true

                    // Reset to copy icon after 1 second
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                        isCopied = false
                    }
                }) {
                    Image(systemName: isCopied ? "checkmark.circle" : "doc.on.doc")
                        .frame(width: 10, height: 10)
                        .font(.system(size: 10))
                }
                .buttonStyle(PlainButtonStyle())
                .foregroundColor(.secondary)
                .opacity(isHovering || isCopied ? 1.0 : 0.0)
                .animation(.easeInOut(duration: 0.2), value: isHovering || isCopied)
            }
            .padding(.horizontal, 10)
            .padding(.top, 10)

            if message.isWaitingForResponse && message.content.isEmpty {
                TypingIndicator()
                    .padding(.horizontal, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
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
        .background(message.role == .user ? Color.blue.opacity(0.2) : Color.gray.opacity(0.1))
        .cornerRadius(12)
        .onHover { hovering in
            isHovering = hovering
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
        MessageView(message: Message(role: .assistant, content: "", modelName: "claude-3-7-sonnet-latest", isWaitingForResponse: true))

        // Sample message with images
        let messageWithImages = Message(
            role: .user,
            content: "Check out these images!",
            images: [NSImage(systemSymbolName: "photo", accessibilityDescription: nil)!]
        )
        MessageView(message: messageWithImages)
    }
    .padding()
}
