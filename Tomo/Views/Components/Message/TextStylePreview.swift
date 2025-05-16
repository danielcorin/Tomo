import SwiftUI
import MarkdownUI

// Preview for text styling options
struct TextStylePreview: View {
    var body: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.large.rawValue) {
            Text("Regular Text")

            Text("Text with formatting")
                .bold()
                .italic()

            Text("Code-like text")
                .font(.system(.body, design: .monospaced))

            Text("Link-styled text")
                .foregroundColor(DesignSystem.Colors.info)
                .underline()

            Markdown("**Bold** and *italic* with `code`")
                .markdownTheme(.gitHub)
                .padding()
                .background(DesignSystem.Colors.background)
                .cornerRadius(DesignSystem.Radius.small.rawValue)

            Markdown("""
            # Header
            Regular text with **bold** and *italic*.

            ```
            let code = "formatted"
            ```
            """)
                .padding()
                .background(DesignSystem.Colors.info.opacity(0.1))
                .cornerRadius(DesignSystem.Radius.small.rawValue)
        }
        .padding()
    }
}
