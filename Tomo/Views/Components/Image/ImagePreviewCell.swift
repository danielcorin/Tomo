import SwiftUI

struct ImagePreviewCell: View {
    let image: NSImage
    let imageData: Data?
    let onRemove: (() -> Void)?
    let sourceApp: String?
    let bundleIdentifier: String?
    let timestamp: Date?

    init(
        image: NSImage,
        imageData: Data? = nil,
        onRemove: (() -> Void)? = nil,
        sourceApp: String? = nil,
        bundleIdentifier: String? = nil,
        timestamp: Date? = nil
    ) {
        self.image = image
        self.imageData = imageData
        self.onRemove = onRemove
        self.sourceApp = sourceApp
        self.bundleIdentifier = bundleIdentifier
        self.timestamp = timestamp
    }

    var body: some View {
        AttachmentCellShell(
            sourceApp: sourceApp,
            bundleIdentifier: bundleIdentifier,
            fallbackSymbol: "photo",
            onRemove: onRemove,
            accessibilityLabel: sourceApp.map { "Image attachment from \($0)" } ?? "Image attachment"
        ) {
            // Color.clear pins the layout size; the aspect-fill image lives in
            // an overlay so a tall image cannot expand the cell and push the
            // header out of view
            DesignSystem.Colors.clear
                .overlay(
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                )
                .clipped()
                // .clipped() limits drawing but not hit testing; without this
                // the overflowing image intercepts clicks on the header above
                .contentShape(Rectangle())
                .draggableImage(image)
        } popoverContent: {
            ImagePreviewPopover(
                image: image,
                imageData: imageData,
                sourceApp: sourceApp,
                bundleIdentifier: bundleIdentifier,
                timestamp: timestamp
            )
        }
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
    .padding()
}
