import Foundation
import SwiftUI

struct MessageImage: Identifiable, Equatable {
    let id: UUID
    let image: NSImage
    let sourceApp: String
    let bundleIdentifier: String?
    let timestamp: Date

    init(id: UUID = UUID(), image: NSImage, sourceApp: String = "Unknown", bundleIdentifier: String? = nil, timestamp: Date = Date()) {
        self.id = id
        self.image = image
        self.sourceApp = sourceApp
        self.bundleIdentifier = bundleIdentifier
        self.timestamp = timestamp
    }

    static func == (lhs: MessageImage, rhs: MessageImage) -> Bool {
        return lhs.id == rhs.id
    }
}
