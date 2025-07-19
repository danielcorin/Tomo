import SwiftUI

struct TextPreviewCell: View {
    let capturedText: CapturedText
    let onRemove: (() -> Void)?
    @State private var showPreview = false
    @State private var isRemoveButtonHovered = false
    @State private var isTextHovered = false

    // Default initializer with onRemove function
    init(capturedText: CapturedText, onRemove: @escaping () -> Void) {
        self.capturedText = capturedText
        self.onRemove = onRemove
    }

    // Overloaded initializer without onRemove function (for message view)
    init(capturedText: CapturedText) {
        self.capturedText = capturedText
        onRemove = nil
    }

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
                        // Try to get app icon using bundle identifier first, then source app name
                        let appIcon: NSImage? = {
                            if let bundleIdentifier = capturedText.bundleIdentifier {
                                return NSWorkspace.shared.appIcon(forBundleIdentifier: bundleIdentifier)
                            } else {
                                return NSWorkspace.shared.appIcon(for: capturedText.sourceApp)
                            }
                        }()

                        if let appIcon = appIcon {
                            Image(nsImage: appIcon)
                                .resizable()
                                .frame(width: DesignSystem.Size.iconSmall, height: DesignSystem.Size.iconSmall)
                        } else {
                            SystemImage("doc.text", size: DesignSystem.Size.iconSmall, color: DesignSystem.Colors.textSecondary)
                        }

                        Text(capturedText.sourceApp)
                            .font(.system(size: 8))
                            .fontWeight(.medium)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .foregroundColor(DesignSystem.Colors.textSecondary)
                    }

                    Spacer()

                    // Remove button (only shown if onRemove is provided)
                    if let onRemove = onRemove {
                        Button(action: onRemove) {
                            SystemImage("xmark.circle.fill", size: DesignSystem.Size.iconSmall, color: DesignSystem.Colors.textPrimary)
                                .background(DesignSystem.Colors.textTertiary.opacity(DesignSystem.Opacity.high))
                                .clipShape(Circle())
                        }
                        .buttonStyle(BorderlessButtonStyle())
                        .withHoverEffectAndCursor($isRemoveButtonHovered)
                    }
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
            .withHoverEffectAndCursor($isTextHovered)
            .popover(isPresented: $showPreview, arrowEdge: .bottom) {
                TextPreviewPopover(capturedText: capturedText)
            }
        }
        .frame(width: 80, height: 80)
    }
}
