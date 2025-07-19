//
//  ImagePreviewPopover.swift
//  Tomo
//
//  Created by AI on 8/25/24.
//

import SwiftUI

struct ImagePreviewPopover: View {
    let image: NSImage
    // Keep these as properties but don't display them
    let sourceApp: String?
    let bundleIdentifier: String?
    let timestamp: Date?

    init(image: NSImage, sourceApp: String? = nil, bundleIdentifier: String? = nil, timestamp: Date? = nil) {
        self.image = image
        self.sourceApp = sourceApp
        self.bundleIdentifier = bundleIdentifier
        self.timestamp = timestamp
    }

    var formattedTimestamp: String? {
        guard let timestamp = timestamp else { return nil }
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter.string(from: timestamp)
    }

    var originalSize: String {
        guard let tiffData = image.tiffRepresentation else { return "Unknown" }
        return ByteCountFormatter.string(fromByteCount: Int64(tiffData.count), countStyle: .file)
    }

    var compressedSize: String {
        let sizeInBytes = image.compressedJpegSize(compressionFactor: 0.7)
        return ByteCountFormatter.string(fromByteCount: Int64(sizeInBytes), countStyle: .file)
    }

    var compressionRatio: String {
        guard let tiffData = image.tiffRepresentation else { return "N/A" }
        let originalBytes = tiffData.count
        let compressedBytes = image.compressedJpegSize(compressionFactor: 0.7)

        if originalBytes > 0 {
            let ratio = (1.0 - Double(compressedBytes) / Double(originalBytes)) * 100
            return String(format: "%.1f%%", ratio)
        }
        return "N/A"
    }

    var imageDimensions: String {
        let size = image.size
        return "\(Int(size.width)) × \(Int(size.height))"
    }

    var compressedImage: NSImage {
        guard let jpegData = image.jpegData(compressionFactor: 0.7),
              let compressedNSImage = NSImage(data: jpegData)
        else {
            return image // Fallback to original if compression fails
        }
        return compressedNSImage
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.medium.rawValue) {
            // Header with app metadata
            if let sourceApp = sourceApp {
                HStack {
                    // App icon and metadata
                    HStack(spacing: DesignSystem.Spacing.small.rawValue) {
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
                                .frame(width: 24, height: 24)
                        } else {
                            Image(systemName: "photo")
                                .font(.system(size: 20))
                                .foregroundColor(.secondary)
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text("Image from \(sourceApp)")
                                .font(.headline)

                            if let formattedTime = formattedTimestamp {
                                Text("Captured at \(formattedTime)")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }

                    Spacer()
                }

                Divider()
            }

            // Image details section
            VStack(alignment: .leading, spacing: DesignSystem.Spacing.small.rawValue) {
                HStack {
                    Text("Dimensions: \(imageDimensions)")
                        .font(.caption)
                        .foregroundColor(.secondary)

                    Spacer()
                }

                HStack {
                    Text("File size: \(compressedSize)")
                        .font(.caption)
                        .foregroundColor(.primary)
                        .fontWeight(.medium)

                    Spacer()
                }

                Divider()
            }

            Image(nsImage: image)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(maxWidth: 600, maxHeight: 600)
                .padding(DesignSystem.Spacing.large)
                .draggableImage(image)
        }
        .frame(minWidth: 300, minHeight: 200)
        .padding()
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
