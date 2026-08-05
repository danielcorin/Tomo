import Foundation
import SwiftUI

struct MessageImage: Identifiable, Equatable, Sendable {
    let id: UUID
    let imageData: Data
    let sourceApp: String
    let bundleIdentifier: String?
    let timestamp: Date

    var image: NSImage {
        DecodedImageCache.image(for: id, data: imageData)
    }

    init(id: UUID = UUID(), imageData: Data, sourceApp: String = "Unknown", bundleIdentifier: String? = nil, timestamp: Date = Date()) {
        self.id = id
        self.imageData = imageData
        self.sourceApp = sourceApp
        self.bundleIdentifier = bundleIdentifier
        self.timestamp = timestamp
    }

    init(id: UUID = UUID(), image: NSImage, sourceApp: String = "Unknown", bundleIdentifier: String? = nil, timestamp: Date = Date()) {
        self.init(
            id: id,
            imageData: image.jpegData(compressionFactor: 0.7) ?? Data(),
            sourceApp: sourceApp,
            bundleIdentifier: bundleIdentifier,
            timestamp: timestamp
        )
    }

    static func == (lhs: MessageImage, rhs: MessageImage) -> Bool {
        return lhs.id == rhs.id
    }
}
