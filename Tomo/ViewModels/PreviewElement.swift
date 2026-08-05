import Foundation

enum PreviewElementType {
    case image
    case text
}

/// A single entry in the composer attachment strip. The id is derived from the
/// underlying attachment's UUID so SwiftUI keeps cell state (hover, open
/// popovers) stable across re-renders.
struct PreviewElement: Identifiable {
    let id: String
    let type: PreviewElementType
    let index: Int
    let timestamp: Date
}
