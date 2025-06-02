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
                    minHeight: 120,
                    onChange: { newText in
                        let trimmedText = newText.trimmingCharacters(in: .whitespacesAndNewlines)
                        UserDefaults.standard.set(trimmedText, forKey: AppConfig.systemPromptKey)
                    }
                )
                .frame(minHeight: 120, maxHeight: 200)
                .padding(8)
                .conditionalMaterial(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: DesignSystem.Radius.large.rawValue))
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
        .frame(maxWidth: .infinity)
    }
}

// Simple NSViewRepresentable that wraps NSTextView with placeholder support
struct NativeTextEditor: NSViewRepresentable {
    @Binding var text: String
    var placeholder: String
    var minHeight: CGFloat = 80
    var onChange: ((String) -> Void)?

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        let textView = scrollView.documentView as! NSTextView

        // Configure scroll view to hide scroll bars when not needed
        scrollView.autohidesScrollers = true
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.scrollerStyle = .overlay

        // Configure text view
        textView.delegate = context.coordinator
        textView.isEditable = true
        textView.isSelectable = true
        textView.allowsUndo = true
        textView.drawsBackground = false
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = CGSize(width: 0, height: CGFloat.greatestFiniteMagnitude)

        // Hide gutter/line numbers
        textView.isRulerVisible = false
        scrollView.hasVerticalRuler = false
        scrollView.hasHorizontalRuler = false

        textView.string = text

        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        let textView = scrollView.documentView as! NSTextView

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
            parent.onChange?(textView.string)
        }
    }
}
