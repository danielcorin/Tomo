import SwiftUI

struct TextPreviewPopover: View {
    let capturedText: CapturedText
    @State private var copiedToClipboard = false
    @State private var copyButtonTimer: Timer?
    @State private var isCopyButtonHovered = false

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.standard.rawValue) {
            AttachmentPopoverHeader(
                sourceApp: capturedText.sourceApp,
                bundleIdentifier: capturedText.bundleIdentifier,
                fallbackSymbol: "doc.text",
                title: capturedText.sourceApp,
                subtitle: "Captured at \(capturedText.formattedTimestamp)"
            ) {
                copyButton
            }

            Divider()

            ScrollView {
                Text(capturedText.text)
                    .font(DesignSystem.Typography.body)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .paddingVertical(DesignSystem.Spacing.xs)
            }
        }
        .padding(DesignSystem.Spacing.large)
        .frame(minWidth: 280, maxWidth: 480, minHeight: 160, maxHeight: 400)
        .onDisappear {
            copyButtonTimer?.invalidate()
        }
    }

    private var copyButton: some View {
        Button(action: copyText) {
            SystemImage(
                copiedToClipboard ? "checkmark" : "doc.on.doc",
                size: DesignSystem.Size.iconMedium,
                color: copiedToClipboard
                    ? DesignSystem.Colors.success
                    : (isCopyButtonHovered ? DesignSystem.Colors.textPrimary : DesignSystem.Colors.textSecondary),
                opacity: DesignSystem.Opacity.full
            )
            .frame(width: DesignSystem.Size.buttonControl, height: DesignSystem.Size.buttonControl)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .withHoverEffectAndCursor($isCopyButtonHovered)
        .help("Copy text")
        .accessibilityLabel("Copy text")
    }

    private func copyText() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(capturedText.text, forType: .string)

        // Show feedback and hide after delay
        copiedToClipboard = true
        copyButtonTimer?.invalidate()
        copyButtonTimer = Timer.scheduledTimer(
            withTimeInterval: DesignSystem.Duration.notification.rawValue,
            repeats: false
        ) { _ in
            Task { @MainActor in
                copiedToClipboard = false
            }
        }
    }
}

#Preview {
    TextPreviewPopover(capturedText: CapturedText(
        text: "This is a sample of captured text that might be fairly long and require scrolling to view completely. It was captured from another application.",
        sourceApp: "Safari",
        bundleIdentifier: "com.apple.Safari",
        timestamp: Date()
    ))
}
