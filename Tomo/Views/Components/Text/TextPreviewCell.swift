import SwiftUI

struct TextPreviewCell: View {
    let capturedText: CapturedText
    let onRemove: (() -> Void)?

    init(capturedText: CapturedText, onRemove: (() -> Void)? = nil) {
        self.capturedText = capturedText
        self.onRemove = onRemove
    }

    var body: some View {
        AttachmentCellShell(
            sourceApp: capturedText.sourceApp,
            bundleIdentifier: capturedText.bundleIdentifier,
            fallbackSymbol: "doc.text",
            onRemove: onRemove,
            accessibilityLabel: "Text attachment from \(capturedText.sourceApp)"
        ) {
            // Only render the first part of the snippet for performance
            Text(String(capturedText.text.prefix(200)))
                .font(.system(size: AttachmentCellMetrics.snippetFontSize))
                .paddingHorizontal(DesignSystem.Spacing.xs)
                .paddingVertical(DesignSystem.Spacing.xs)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .clipped()
        } popoverContent: {
            TextPreviewPopover(capturedText: capturedText)
        }
    }
}
