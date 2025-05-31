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
    let timestamp: Date?

    init(image: NSImage, sourceApp: String? = nil, timestamp: Date? = nil) {
        self.image = image
        self.sourceApp = sourceApp
        self.timestamp = timestamp
    }

    var formattedTimestamp: String? {
        guard let timestamp = timestamp else { return nil }
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter.string(from: timestamp)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.medium.rawValue) {
            // Header with app metadata
            if let sourceApp = sourceApp {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Image from \(sourceApp)")
                            .font(.headline)

                        if let formattedTime = formattedTimestamp {
                            Text("Captured at \(formattedTime)")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }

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
        timestamp: Date()
    )
}
