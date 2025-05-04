import SwiftUI

struct TextPreviewCell: View {
    let capturedText: CapturedText
    let onRemove: () -> Void
    @State private var showPreview = false

    var body: some View {
        ZStack(alignment: .top) {
            // Background and border
            RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.rawValue)
                .fill(DesignSystem.Colors.background)
                .overlay(
                    RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.rawValue)
                        .stroke(DesignSystem.Colors.border, lineWidth: DesignSystem.Layout.defaultStrokeWidth)
                )
                .frame(width: 80, height: 80)

            // Content with fixed header
            VStack(alignment: .leading, spacing: 0) {
                // Fixed header area with app name and close button
                HStack {
                    // App info
                    HStack(spacing: DesignSystem.Spacing.tiny.rawValue) {
                        SystemImage("doc.text", size: DesignSystem.Size.iconSmall, color: DesignSystem.Colors.textSecondary)

                        Text(capturedText.sourceApp)
                            .font(.system(size: 8))
                            .fontWeight(.medium)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .foregroundColor(DesignSystem.Colors.textSecondary)
                    }

                    Spacer()

                    // Remove button
                    Button(action: onRemove) {
                        SystemImage("xmark.circle.fill", size: DesignSystem.Size.iconSmall, color: DesignSystem.Colors.textPrimary)
                            .background(DesignSystem.Colors.textTertiary.opacity(DesignSystem.Opacity.high))
                            .clipShape(Circle())
                    }
                    .buttonStyle(BorderlessButtonStyle())
                }
                .paddingHorizontal(DesignSystem.Spacing.xs)
                .frame(height: 16)
                .background(DesignSystem.Colors.background.opacity(DesignSystem.Opacity.medium))
                .zIndex(1) // Ensure header stays on top

                // Divider
                Divider()
                    .paddingHorizontal(DesignSystem.Spacing.tiny)

                // Scrollable text area
                ScrollView(.vertical, showsIndicators: false) {
                    Text(capturedText.text)
                        .font(.system(size: 9))
                        .lineLimit(nil) // Allow unlimited lines within the scroll view
                        .paddingHorizontal(DesignSystem.Spacing.xs)
                        .paddingVertical(DesignSystem.Spacing.xs)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 60) // Increase scroll area height
            }
            .frame(width: 80, height: 80)
            .clipShape(RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.rawValue))
            .onTapGesture {
                withAnimation(.easeInOut(duration: DesignSystem.Duration.fast.rawValue)) {
                    showPreview = true
                }
            }
            .popover(isPresented: $showPreview, arrowEdge: .bottom) {
                TextPreviewPopover(capturedText: capturedText)
            }
        }
        .frame(width: 80, height: 80)
    }
}
