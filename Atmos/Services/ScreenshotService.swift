//
//  ScreenshotService.swift
//  Atmos
//
//  Created by AI on 8/25/24.
//

import Foundation
import SwiftUI
import OSLog

@MainActor
class ScreenshotService: ObservableObject {
    private let logger = Logger(subsystem: "com.wvlen.Atmos", category: "ScreenshotService")

    // Used to store the capture permissions status
    @Published var isScreenCapturePermissionGranted = false

    // Capture a specific window using the system screencapture tool
    func captureSelectedWindow() async throws -> NSImage {
        // Run the screencapture command in a separate process
        let success = await withCheckedContinuation { continuation in
            Task.detached(priority: .userInitiated) {
                let success = await self.screenshotWindowAndSuccess()
                continuation.resume(returning: success)
            }
        }

        guard success else {
            throw ScreenshotError.windowCaptureFailed
        }

        // Get the image from the clipboard
        let image = getImageFromPasteboard()

        // Ensure we got a valid image
        guard image.isValid else {
            throw ScreenshotError.clipboardEmpty
        }

        return image
    }

    // Capture an interactive screenshot using the system screencapture tool
    func captureInteractiveScreenshot() async throws -> NSImage {
        // Run the screencapture command in a separate process
        let success = await withCheckedContinuation { continuation in
            Task.detached(priority: .userInitiated) {
                let success = await self.screenshotInteractiveAndSuccess()
                continuation.resume(returning: success)
            }
        }

        guard success else {
            throw ScreenshotError.interactiveCaptureFailled
        }

        // Get the image from the clipboard
        let image = getImageFromPasteboard()

        // Ensure we got a valid image
        guard image.isValid else {
            throw ScreenshotError.clipboardEmpty
        }

        return image
    }

    // Capture the full screen using the system screencapture tool
    func captureFullScreen() async throws -> NSImage {
        // Run the screencapture command in a separate process
        let success = await withCheckedContinuation { continuation in
            Task.detached(priority: .userInitiated) {
                let success = await self.screenshotFullScreenAndSuccess()
                continuation.resume(returning: success)
            }
        }

        guard success else {
            throw ScreenshotError.fullScreenCaptureFailed
        }

        // Get the image from the clipboard
        let image = getImageFromPasteboard()

        // Ensure we got a valid image
        guard image.isValid else {
            throw ScreenshotError.clipboardEmpty
        }

        return image
    }

    // Takes a screenshot of a user-selected window and puts it on the clipboard
    private func screenshotWindowAndSuccess() async -> Bool {
        let task = Process()
        task.launchPath = "/usr/sbin/screencapture"
        task.arguments = ["-cw"] // -c = to clipboard, -w = select window
        task.launch()
        task.waitUntilExit()
        let status = task.terminationStatus
        return status == 0
    }

    // Takes an interactive screenshot and puts it on the clipboard
    private func screenshotInteractiveAndSuccess() async -> Bool {
        let task = Process()
        task.launchPath = "/usr/sbin/screencapture"
        task.arguments = ["-ci"] // -c = to clipboard, -i = interactive mode
        task.launch()
        task.waitUntilExit()
        let status = task.terminationStatus
        return status == 0
    }

    // Takes a full screen screenshot and puts it on the clipboard
    private func screenshotFullScreenAndSuccess() async -> Bool {
        let task = Process()
        task.launchPath = "/usr/sbin/screencapture"
        task.arguments = ["-c"] // -c = to clipboard (captures full screen by default)
        task.launch()
        task.waitUntilExit()
        let status = task.terminationStatus
        return status == 0
    }

    // Retrieves an image from the system pasteboard/clipboard
    private func getImageFromPasteboard() -> NSImage {
        let pasteboard = NSPasteboard.general

        guard pasteboard.canReadItem(withDataConformingToTypes: NSImage.imageTypes) else {
            return NSImage()
        }

        guard let image = NSImage(pasteboard: pasteboard) else {
            return NSImage()
        }

        return image
    }

    enum ScreenshotError: Error, LocalizedError {
        case windowCaptureFailed
        case clipboardEmpty
        case interactiveCaptureFailled
        case fullScreenCaptureFailed

        var errorDescription: String? {
            switch self {
            case .windowCaptureFailed:
                return "Failed to capture window"
            case .clipboardEmpty:
                return "No image found in clipboard"
            case .interactiveCaptureFailled:
                return "Failed to capture interactive screenshot"
            case .fullScreenCaptureFailed:
                return "Failed to capture full screen"
            }
        }
    }
}

