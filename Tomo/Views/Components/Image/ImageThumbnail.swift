import SwiftUI

struct ImageThumbnail: View {
    // Support both direct NSImage and MessageImage
    private var sourceApp: String?
    private var timestamp: Date?
    private var messageImage: MessageImage?

    // Default initializer for NSImage
    init(image: NSImage) {
        self.sourceApp = nil
        self.timestamp = nil
        self.messageImage = nil
    }

    // Convenience initializer for MessageImage
    init(messageImage: MessageImage) {
        self.sourceApp = messageImage.sourceApp
        self.timestamp = messageImage.timestamp
        self.messageImage = messageImage
    }

    @State private var showPreview = false
    @State private var isHovered = false

    var body: some View {
        ZStack(alignment: .top) {
            // Background and border for entire cell
            RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.rawValue)
                .fill(DesignSystem.Colors.background)
            .overlay(
                RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.rawValue)
                    .stroke(DesignSystem.Colors.border, lineWidth: DesignSystem.Layout.defaultStrokeWidth)
            )
                .frame(width: 80, height: 80)

            VStack(alignment: .leading, spacing: 0) {
                // Fixed header area with app name
                if let sourceApp = messageImage?.sourceApp {
                    HStack {
                        // App info
                        HStack(spacing: DesignSystem.Spacing.tiny.rawValue) {
                            // Try to get app icon, fall back to system icon
                            if let appIcon = NSWorkspace.shared.appIcon(for: sourceApp) {
                                Image(nsImage: appIcon)
                                    .resizable()
                                    .frame(width: DesignSystem.Size.iconSmall, height: DesignSystem.Size.iconSmall)
                            } else {
                                SystemImage("photo", size: DesignSystem.Size.iconSmall, color: DesignSystem.Colors.textSecondary)
                            }

                            Text(sourceApp)
                                .font(.system(size: 8))
                                .fontWeight(.medium)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .foregroundColor(DesignSystem.Colors.textSecondary)
                        }

                        Spacer()
                    }
                    .paddingHorizontal(DesignSystem.Spacing.xs)
                    .frame(height: 16)
                    .background(DesignSystem.Colors.background.opacity(DesignSystem.Opacity.medium))
                    .zIndex(1) // Ensure header stays on top

                    // Divider
                    Divider()
                        .paddingHorizontal(DesignSystem.Spacing.tiny)
                }

                // Image preview
                Image(nsImage: messageImage?.image ?? NSImage())
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(maxWidth: 80, maxHeight: sourceApp != nil ? 60 : 80)
                    .clipped()
            }
            .frame(width: 80, height: 80)
            .clipShape(RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.rawValue))
            .onTapGesture {
                showPreview = true
            }
            .withHoverEffectAndCursor($isHovered)
            .popover(isPresented: $showPreview, arrowEdge: .bottom) {
                if let messageImage = messageImage {
                    ImagePreviewPopover(
                        image: messageImage.image,
                        sourceApp: messageImage.sourceApp,
                        timestamp: messageImage.timestamp
                    )
                }
            }
        }
        .frame(width: 80, height: 80)
    }
}

#Preview {
    ImageThumbnail(
        messageImage: MessageImage(
            image: NSImage(systemSymbolName: "photo", accessibilityDescription: "Test Image") ?? NSImage(),
            sourceApp: "Photos",
            timestamp: Date()
        )
    )
}
