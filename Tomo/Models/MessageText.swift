import Foundation
import SwiftUI

struct MessageText: Identifiable, Equatable {
    let id: UUID
    let text: String
    let sourceApp: String
    let timestamp: Date

    init(id: UUID = UUID(), text: String, sourceApp: String, timestamp: Date = Date()) {
        self.id = id
        self.text = text
        self.sourceApp = sourceApp
        self.timestamp = timestamp
    }

    static func == (lhs: MessageText, rhs: MessageText) -> Bool {
        return lhs.id == rhs.id
    }
}
