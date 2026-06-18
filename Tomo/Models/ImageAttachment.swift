import Foundation
import SwiftUI

struct ImageAttachment: Identifiable, Equatable {
    let id: UUID
    let image: NSImage
    let sourceApp: String
    let bundleIdentifier: String?
    let timestamp: Date

    init(
        id: UUID = UUID(),
        image: NSImage,
        sourceApp: String = "Unknown App",
        bundleIdentifier: String? = nil,
        timestamp: Date = Date()
    ) {
        self.id = id
        self.image = image
        self.sourceApp = sourceApp
        self.bundleIdentifier = bundleIdentifier
        self.timestamp = timestamp
    }

    static func == (lhs: ImageAttachment, rhs: ImageAttachment) -> Bool {
        return lhs.id == rhs.id
    }
}
