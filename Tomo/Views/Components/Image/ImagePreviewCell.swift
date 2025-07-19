import SwiftUI

struct ImagePreviewCell: View {
    let image: NSImage
    let onRemove: (() -> Void)?
    let sourceApp: String?
    let bundleIdentifier: String?
    let timestamp: Date?
    @State private var showPreview = false
    @State private var isRemoveButtonHovered = false
    @State private var isImageHovered = false

    // Default initializer with onRemove function
    init(image: NSImage, onRemove: @escaping () -> Void, sourceApp: String? = nil, bundleIdentifier: String? = nil, timestamp: Date? = nil) {
        self.image = image
        self.onRemove = onRemove
        self.sourceApp = sourceApp
        self.bundleIdentifier = bundleIdentifier
        self.timestamp = timestamp
    }

    // Overloaded initializer without onRemove function (for message view)
    init(image: NSImage, sourceApp: String? = nil, bundleIdentifier: String? = nil, timestamp: Date? = nil) {
        self.image = image
        onRemove = nil
        self.sourceApp = sourceApp
        self.bundleIdentifier = bundleIdentifier
        self.timestamp = timestamp
    }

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
                // Fixed header area with app name and close button
                HStack {
                    // App info
                    if let sourceApp = sourceApp {
                        HStack(spacing: DesignSystem.Spacing.tiny.rawValue) {
                            // Try to get app icon using bundle identifier first, then source app name
                            let appIcon: NSImage? = {
                                if let bundleIdentifier = bundleIdentifier {
                                    return NSWorkspace.shared.appIcon(forBundleIdentifier: bundleIdentifier)
                                } else {
                                    return NSWorkspace.shared.appIcon(for: sourceApp)
                                }
                            }()

                            if let appIcon = appIcon {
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
                    } else {
                        Spacer()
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

                if sourceApp != nil {
                    // Divider
                    Divider()
                        .paddingHorizontal(DesignSystem.Spacing.tiny)
                }

                // Image preview
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(maxWidth: 80, maxHeight: 60)
                    .clipped()
            }
            .frame(width: 80, height: 80)
            .clipShape(RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.rawValue))
            .onTapGesture {
                showPreview = true
            }
            .withHoverEffectAndCursor($isImageHovered)
            .popover(isPresented: $showPreview, arrowEdge: .bottom) {
                ImagePreviewPopover(image: image, sourceApp: sourceApp, bundleIdentifier: bundleIdentifier, timestamp: timestamp)
            }
        }
        .frame(width: 80, height: 80)
    }
}

#Preview {
    ImagePreviewCell(
        image: NSImage(systemSymbolName: "photo", accessibilityDescription: "Test Image") ?? NSImage(),
        onRemove: {},
        sourceApp: "Photos",
        bundleIdentifier: nil,
        timestamp: Date()
    )
}
