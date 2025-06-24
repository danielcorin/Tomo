//
//  NSImage+Compression.swift
//  Tomo
//
//  Created by AI on 1/15/25.
//

import Foundation
import AppKit

extension NSImage {
    /// Converts the image to JPEG format with specified compression factor
    /// - Parameter compressionFactor: Compression quality from 0.0 (lowest) to 1.0 (highest). Default is 0.7
    /// - Returns: JPEG data or nil if conversion fails
    func jpegData(compressionFactor: CGFloat = 0.7) -> Data? {
        guard let cgImage = self.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }

        let imageRep = NSBitmapImageRep(cgImage: cgImage)
        imageRep.size = self.size

        return imageRep.representation(using: .jpeg, properties: [.compressionFactor: compressionFactor])
    }

    /// Returns the base64 encoded string of the JPEG compressed image
    /// - Parameter compressionFactor: Compression quality from 0.0 (lowest) to 1.0 (highest). Default is 0.7
    /// - Returns: Base64 encoded string or nil if conversion fails
    func base64EncodedString(compressionFactor: CGFloat = 0.7) -> String? {
        guard let jpegData = jpegData(compressionFactor: compressionFactor) else { return nil }
        return jpegData.base64EncodedString()
    }

    /// Returns the size in bytes of the JPEG compressed image
    /// - Parameter compressionFactor: Compression quality from 0.0 (lowest) to 1.0 (highest). Default is 0.7
    /// - Returns: Size in bytes or 0 if conversion fails
    func compressedJpegSize(compressionFactor: CGFloat = 0.7) -> Int {
        guard let jpegData = jpegData(compressionFactor: compressionFactor) else { return 0 }
        return jpegData.count
    }

    /// Returns the MIME type for JPEG images
    func jpegMimeType() -> String {
        return "image/jpeg"
    }
}
