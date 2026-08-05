//
//  ImagePreviewPopover.swift
//  Tomo
//

import SwiftUI

struct ImagePreviewPopover: View {
    let image: NSImage
    let sourceApp: String?
    let bundleIdentifier: String?
    let timestamp: Date?
    private let fileSizeText: String

    init(
        image: NSImage,
        imageData: Data? = nil,
        sourceApp: String? = nil,
        bundleIdentifier: String? = nil,
        timestamp: Date? = nil
    ) {
        self.image = image
        self.sourceApp = sourceApp
        self.bundleIdentifier = bundleIdentifier
        self.timestamp = timestamp
        // Computed once here: falling back to a JPEG re-encode is too expensive
        // to run on every body evaluation.
        let byteCount = imageData?.count ?? image.compressedJpegSize(compressionFactor: 0.7)
        fileSizeText = ByteCountFormatter.string(fromByteCount: Int64(byteCount), countStyle: .file)
    }

    private var formattedTimestamp: String? {
        guard let timestamp = timestamp else { return nil }
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter.string(from: timestamp)
    }

    private var detailText: String {
        let size = image.size
        return "\(Int(size.width)) × \(Int(size.height)) • \(fileSizeText)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.standard.rawValue) {
            AttachmentPopoverHeader(
                sourceApp: sourceApp,
                bundleIdentifier: bundleIdentifier,
                fallbackSymbol: "photo",
                title: sourceApp ?? "Image",
                subtitle: formattedTimestamp.map { "Added at \($0)" }
            )

            Divider()

            Image(nsImage: image)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(maxWidth: 480, maxHeight: 400)
                .cornerRadius(DesignSystem.Radius.small)
                .draggableImage(image)
                .help("Drag to copy the image to another app")

            Text(detailText)
                .font(DesignSystem.Typography.caption)
                .foregroundColor(DesignSystem.Colors.textSecondary)
        }
        .padding(DesignSystem.Spacing.large)
        .frame(minWidth: 260)
    }
}

#Preview {
    ImagePreviewPopover(
        image: NSImage(systemSymbolName: "photo", accessibilityDescription: "Test Image") ?? NSImage(),
        sourceApp: "Photos",
        bundleIdentifier: "com.apple.Photos",
        timestamp: Date()
    )
}
