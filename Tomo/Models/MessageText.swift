import Foundation
import SwiftUI

struct MessageText: Identifiable, Equatable, Sendable {
    let id: UUID
    let text: String
    let sourceApp: String
    let bundleIdentifier: String?
    let timestamp: Date

    init(id: UUID = UUID(), text: String, sourceApp: String, bundleIdentifier: String? = nil, timestamp: Date = Date()) {
        self.id = id
        self.text = text
        self.sourceApp = sourceApp
        self.bundleIdentifier = bundleIdentifier
        self.timestamp = timestamp
    }

    static func == (lhs: MessageText, rhs: MessageText) -> Bool {
        return lhs.id == rhs.id
    }
}
