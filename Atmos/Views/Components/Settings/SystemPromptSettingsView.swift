import SwiftUI
import AppKit

struct SystemPromptSettingsView: View {
    @Binding var systemPrompt: String
    let contentPadding: CGFloat

    var body: some View {
        VStack(spacing: DesignSystem.Spacing.large.rawValue) {
            FormField(label: "System Prompt", systemImage: "text.bubble") {
                NativeTextEditor(
                    text: $systemPrompt,
                    placeholder: "Enter instructions for the AI assistant...",
                    minHeight: 120
                )
                .frame(minHeight: 120, maxHeight: 200)
                .padding(8)
                .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: DesignSystem.Radius.large.rawValue))
                .overlay(
                    RoundedRectangle(cornerRadius: DesignSystem.Radius.large.rawValue)
                        .stroke(Color.gray.opacity(DesignSystem.Opacity.light), lineWidth: DesignSystem.Layout.defaultStrokeWidth)
                )
            }

            Text("The system prompt provides initial instructions to the AI model and helps guide its responses.")
                .font(DesignSystem.Typography.caption)
                .foregroundStyle(DesignSystem.Colors.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, DesignSystem.Spacing.base.rawValue)
        }
        .padding(.horizontal, contentPadding)
        .frame(maxWidth: .infinity)
    }
}

// Simple NSViewRepresentable that wraps NSTextView with placeholder support
struct NativeTextEditor: NSViewRepresentable {
    @Binding var text: String
    var placeholder: String
    var minHeight: CGFloat = 80

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        let textView = scrollView.documentView as! NSTextView

        textView.delegate = context.coordinator
        textView.isEditable = true
        textView.isSelectable = true
        textView.allowsUndo = true
        textView.drawsBackground = false

        // Set actual text content
        textView.string = text

        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        let textView = scrollView.documentView as! NSTextView

        // Only update if the text has changed externally
        if textView.string != text {
            textView.string = text
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    class Coordinator: NSObject, NSTextViewDelegate {
        var parent: NativeTextEditor

        init(_ parent: NativeTextEditor) {
            self.parent = parent
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            parent.text = textView.string
        }
    }
}
