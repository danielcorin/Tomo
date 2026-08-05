import SwiftUI

enum AttachmentCellMetrics {
    /// Square edge length of an attachment thumbnail cell
    static let size: CGFloat = 80
    /// Height of the source-app header band
    static let headerHeight: CGFloat = 16
    /// Font size for the source-app label (cells are too small for the token scale)
    static let labelFontSize: CGFloat = 8
    /// Font size for text snippet previews
    static let snippetFontSize: CGFloat = 9
}

/// Shared chrome for attachment thumbnails in the composer strip and in sent
/// messages: rounded card, source-app header with optional remove button, and
/// a tap-to-preview popover.
struct AttachmentCellShell<Content: View, Popover: View>: View {
    let sourceApp: String?
    let bundleIdentifier: String?
    let fallbackSymbol: String
    let onRemove: (() -> Void)?
    let accessibilityLabel: String
    @ViewBuilder let content: () -> Content
    @ViewBuilder let popoverContent: () -> Popover

    @State private var showPreview = false
    @State private var isRemoveButtonHovered = false
    @State private var isCellHovered = false

    private var showsHeader: Bool {
        sourceApp != nil || onRemove != nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if showsHeader {
                header

                Divider()
                    .paddingHorizontal(DesignSystem.Spacing.tiny)
            }

            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(width: AttachmentCellMetrics.size, height: AttachmentCellMetrics.size)
        .background(DesignSystem.Colors.background)
        .clipShape(RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.rawValue))
        .overlay(
            RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.rawValue)
                .stroke(
                    isCellHovered
                        ? DesignSystem.Colors.textTertiary
                        : DesignSystem.Colors.border,
                    lineWidth: DesignSystem.Layout.defaultStrokeWidth
                )
        )
        .contentShape(RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.rawValue))
        .onTapGesture {
            showPreview = true
        }
        .withHoverEffectAndCursor($isCellHovered)
        .animate(DesignSystem.Duration.hover, value: isCellHovered)
        .popover(isPresented: $showPreview, arrowEdge: .bottom) {
            popoverContent()
        }
        // As a sibling overlay on the whole cell the remove button always
        // hit-tests above the cell's content and tap gesture
        .overlay(alignment: .topTrailing) {
            if let onRemove = onRemove {
                removeButton(onRemove)
            }
        }
        .help("Click to preview")
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilityLabel)
    }

    private var header: some View {
        HStack {
            if let sourceApp = sourceApp {
                HStack(spacing: DesignSystem.Spacing.tiny.rawValue) {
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
                        SystemImage(fallbackSymbol, size: DesignSystem.Size.iconSmall, color: DesignSystem.Colors.textSecondary)
                    }

                    Text(sourceApp)
                        .font(.system(size: AttachmentCellMetrics.labelFontSize))
                        .fontWeight(.medium)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .foregroundColor(DesignSystem.Colors.textSecondary)
                }
            }

            Spacer(minLength: 0)
        }
        .paddingHorizontal(DesignSystem.Spacing.xs)
        // Trailing space stays clear for the remove-button overlay
        .padding(.trailing, onRemove != nil ? DesignSystem.Size.iconMedium : 0)
        .frame(height: AttachmentCellMetrics.headerHeight)
        .background(DesignSystem.Colors.background.opacity(DesignSystem.Opacity.medium))
        .zIndex(1)
    }

    private func removeButton(_ onRemove: @escaping () -> Void) -> some View {
        Button(action: onRemove) {
            SystemImage(
                "xmark.circle.fill",
                size: DesignSystem.Size.iconMedium,
                color: isRemoveButtonHovered
                    ? DesignSystem.Colors.textPrimary
                    : DesignSystem.Colors.textSecondary,
                opacity: DesignSystem.Opacity.full
            )
            .background(Circle().fill(DesignSystem.Colors.background))
            .padding(DesignSystem.Spacing.tiny)
            .contentShape(Rectangle())
        }
        .buttonStyle(BorderlessButtonStyle())
        .withHoverEffectAndCursor($isRemoveButtonHovered)
        .help("Remove attachment")
        .accessibilityLabel("Remove attachment")
    }
}
