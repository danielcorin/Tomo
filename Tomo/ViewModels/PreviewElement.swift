import Foundation
import SwiftUI

struct ImageWithTimestamp {
    let image: NSImage
    let timestamp: Date
}

enum PreviewElementType {
    case image
    case text
}

struct PreviewElement: Identifiable {
    let id = UUID()
    let type: PreviewElementType
    let index: Int?
    let timestamp: Date
}
