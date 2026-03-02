import SwiftUI

#Preview("Markdown Modifier Usage") {
    VStack(spacing: DesignSystem.Spacing.large.rawValue) {
        MessageView(message: Message(role: .user, content: """
        # User Question

        This is some *emphasized* text and **bold** text.

        - List item 1
        - List item 2

        ```swift
        func helloWorld() {
            print("Hello, world!")
        }
        ```

        [Link to Apple](https://apple.com)
        """, images: []))
            .environmentObject(ChatViewModel())

        MessageView(message: Message(role: .assistant, content: """
        # Assistant Response

        I'll help you with that. Here's some *emphasized* text and **bold** text too.

        1. Ordered list item 1
        2. Ordered list item 2

        > This is a blockquote that should look nice

        ```python
        def hello_world():
            print("Hello, world!")
        ```

        Check out this [helpful link](https://www.example.com)!
        """, images: []))
            .environmentObject(ChatViewModel())
    }
    .padding()
}

#Preview("Text Styling") {
    TextStylePreview()
}
