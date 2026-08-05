import AppKit
import Foundation

/// Caches NSImages decoded from attachment JPEG data. Attachment structs store
/// raw `Data`, and their views re-request the image on every render — without
/// a cache each keystroke in the composer re-decodes every attachment.
enum DecodedImageCache {
    private static let cache = NSCache<NSUUID, NSImage>()

    static func image(for id: UUID, data: Data) -> NSImage {
        if let cached = cache.object(forKey: id as NSUUID) {
            return cached
        }
        let image = NSImage(data: data) ?? NSImage()
        cache.setObject(image, forKey: id as NSUUID)
        return image
    }
}
