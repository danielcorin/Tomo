//
//  MessageView.swift
//  Atmos
//
//  Created by AI on 4/15/25.
//

import SwiftUI
import MarkdownUI

struct MessageView: View {
    let message: Message
    @EnvironmentObject private var chatViewModel: ChatViewModel
    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered = false
    @State private var showCopied = false
    @State private var isCopyButtonHovered = false
    @State private var isReloadButtonHovered = false
    @State private var isTrashButtonHovered = false
    @State private var showDeleteConfirmation = false
    @State private var isMarkdownToggleHovered = false
    @State private var showRawMarkdown = false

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
                            .help("Regenerate this response with a new completion")
                            .onHover { hovering in
                                isReloadButtonHovered = hovering
                            }
                        }
                    }
                }

                // Markdown toggle button
                ZStack {
                    Color.clear
                        .frame(width: 16, height: 16)

                    if isHovered && !message.content.isEmpty {
                        Button {
                            showRawMarkdown.toggle()
                        } label: {
                            Image(systemName: showRawMarkdown ? "doc.text" : "doc.plaintext")
                                .font(.system(size: 10))
                                .foregroundColor(.secondary.opacity(0.7))
                                .opacity(isMarkdownToggleHovered ? 1.0 : 0.7)
                        }
                        .buttonStyle(PlainButtonStyle())
                        .transition(.opacity)
                        .help(showRawMarkdown ? "Show rendered markdown" : "Show raw markdown")
                        .onHover { hovering in
                            isMarkdownToggleHovered = hovering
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
                        .help(showCopied ? "Copied to clipboard" : "Copy message")
                        .onHover { hovering in
                            isCopyButtonHovered = hovering
                        }
                    }
                }

                // Truncated indicator - moved to after action buttons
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

                // Error indicator - moved to after action buttons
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
            } else if showRawMarkdown {
                // Show raw text when toggled
                ScrollView {
                    Text(message.content)
                        .font(.system(.body, design: .monospaced))
                        .padding(.horizontal, 10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .frame(maxHeight: 400)
            } else {
                // Render message content as markdown
                MarkdownView(content: message.content, role: message.role)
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
                Color.red.opacity(colorScheme == .dark ? 0.2 : 0.05) :
                (message.role == .user ?
                 Color.blue.opacity(colorScheme == .dark ? 0.15 : 0.1) :
                 Color.gray.opacity(colorScheme == .dark ? 0.1 : 0.05))
        )
        .overlay(
            message.error != nil ?
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.red.opacity(colorScheme == .dark ? 0.4 : 0.3), lineWidth: 1) :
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

// Extend the preview to show markdown formatting examples
#Preview {
    VStack(spacing: 16) {
        MessageView(message: Message(role: .user, content: """
        # User Question

        What's the best way to learn programming? I'm a complete beginner and feeling overwhelmed by all the options.

        I've heard about:
        - Python
        - JavaScript
        - Ruby
        - Swift

        Which one should I start with?
        """))

        MessageView(message: Message(role: .assistant, content: """
        # Learning Programming

        The best way to learn programming is by building projects that interest you. As a beginner, I recommend starting with **Python** due to its readable syntax and wide application.

        ## Tips for beginners:
        1. Start small and achievable
        2. Be consistent with daily practice
        3. Don't be afraid to make mistakes

        Reading documentation and tutorials is helpful, but nothing beats hands-on experience.

        ---

        ### Sample Python Code:

        ```python
        # A simple example
        def hello_world():
            print("Hello, world!")

        # Call the function
        hello_world()
        ```

        > "The only way to learn a new programming language is by writing programs in it." - Dennis Ritchie
        """, modelName: "claude-3-7-sonnet-latest"))

        MessageView(message: Message(role: .user, content: "How much time should I spend coding each day?"))

        MessageView(message: Message(role: .assistant, content: """
        Even 30 minutes of focused coding daily is better than occasional marathon sessions. Consistency is key. As you build the habit, you can gradually increase your time.

        | Time Spent | Benefit Level | Notes |
        | ---------- | ------------- | ----- |
        | 30 min     | Good          | Great for beginners |
        | 1 hour     | Better        | Sweet spot for most |
        | 2+ hours   | Best          | For deep learning |

        ## Your Programming Learning Plan

        - [x] Choose a first language (Python)
        - [ ] Complete an online beginner course
        - [ ] Build a small project (calculator, todo app)
        - [ ] Join a coding community
        - [ ] Contribute to an open source project

        Remember that learning to code is a marathon, not a sprint. [Check out freeCodeCamp](https://www.freecodecamp.org/) for free structured learning paths.
        """, wasTruncated: true, modelName: "claude-3-7-sonnet-latest"))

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

    // Add a new preview for the modifier usage
    VStack(alignment: .leading, spacing: 20) {
        Text("Regular Text")

        Text("With Markdown Modifier:")

        Markdown("""
        # Using the Modifier

        This demonstrates the **markdownStyle** modifier being used on a `Markdown` view outside of the MessageView.

        1. Easy to use
        2. Consistent styling
        3. Role-based theming

        ```swift
        Markdown(content)
            .markdownStyle(for: .assistant)
        ```
        """)
        .markdownStyle()
        .padding()
        .background(Color.gray.opacity(0.1))
        .cornerRadius(8)

        Markdown("""
        # User Style

        The same modifier with **user** role applied:

        - Different colors
        - Same formatting rules
        - Consistent experience

        ```swift
        Markdown(content)
            .markdownStyle(for: .user)
        ```
        """)
        .markdownStyle(for: .user)
        .padding()
        .background(Color.blue.opacity(0.1))
        .cornerRadius(8)
    }
    .padding()
    .previewDisplayName("Markdown Modifier Usage")
}
