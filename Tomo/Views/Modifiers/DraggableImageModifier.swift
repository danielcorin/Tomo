import SwiftUI
import UniformTypeIdentifiers

struct DraggableImageModifier: ViewModifier {
    let image: NSImage

    func body(content: Content) -> some View {
        content
            .onDrag {
                let provider = NSItemProvider()

                // Prioritize PNG as the primary format
                if let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                    let bitmapRep = NSBitmapImageRep(cgImage: cgImage)
                    if let pngData = bitmapRep.representation(using: .png, properties: [:]) {
                        provider.registerDataRepresentation(forTypeIdentifier: UTType.png.identifier, visibility: .all) { completion in
                            completion(pngData, nil)
                            return nil
                        }
                    }
                }

                // Add TIFF as fallback for maximum compatibility
                if let tiffData = image.tiffRepresentation {
                    provider.registerDataRepresentation(forTypeIdentifier: UTType.tiff.identifier, visibility: .all) { completion in
                        completion(tiffData, nil)
                        return nil
                    }
                }

                // Add JPEG as additional fallback
                if let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                    let bitmapRep = NSBitmapImageRep(cgImage: cgImage)
                    if let jpegData = bitmapRep.representation(using: .jpeg, properties: [:]) {
                        provider.registerDataRepresentation(forTypeIdentifier: UTType.jpeg.identifier, visibility: .all) { completion in
                            completion(jpegData, nil)
                            return nil
                        }
                    }
                }

                return provider
            }
    }
}

extension View {
    func draggableImage(_ image: NSImage) -> some View {
        modifier(DraggableImageModifier(image: image))
    }
}
