//
//  ScreenshotService.swift
//  Tomo
//
//  Created by AI on 8/25/24.
//

import Foundation
import SwiftUI
import OSLog

@MainActor
class ScreenshotService: ObservableObject {
    private let logger = Logger(subsystem: "com.wvlen.Tomo", category: "ScreenshotService")

    // Used to store the capture permissions status
    @Published var isScreenCapturePermissionGranted = false

    func captureSelectedWindow() async throws -> NSImage {
        return try await performScreenshotCapture(type: .window)
    }

    func captureInteractiveScreenshot() async throws -> NSImage {
        return try await performScreenshotCapture(type: .interactive)
    }

    func captureFullScreen() async throws -> NSImage {
        return try await performScreenshotCapture(type: .fullScreen)
    }

    // Unified screenshot capture that can be cancelled at any level
    private func performScreenshotCapture(type: ScreenshotType) async throws -> NSImage {
        // Check if already cancelled before starting
        try Task.checkCancellation()

        let success = await withTaskCancellationHandler {
            // The actual screenshot operation
            return await executeScreenshotCommand(type: type)
        } onCancel: {
            // This will be called if the task gets cancelled
            logger.info("Screenshot capture cancelled")
        }

        // Check cancellation after command execution
        try Task.checkCancellation()

        guard success else {
            switch type {
            case .window:
                throw ScreenshotError.windowCaptureFailed
            case .interactive:
                throw ScreenshotError.interactiveCaptureFailled
            case .fullScreen:
                throw ScreenshotError.fullScreenCaptureFailed
            }
        }

        // Check cancellation before clipboard access
        try Task.checkCancellation()

        let image = getImageFromPasteboard()

        guard image.isValid else {
            throw ScreenshotError.clipboardEmpty
        }

        return image
    }

    // Execute the actual screencapture command with cancellation support
    private func executeScreenshotCommand(type: ScreenshotType) async -> Bool {
        return await withCheckedContinuation { continuation in
            let task = Process()
            task.launchPath = "/usr/sbin/screencapture"
            task.arguments = type.arguments

            // Store reference to the process so we can terminate it on cancellation
            let cancellationHandler = Task {
                // Wait for potential cancellation
                while !Task.isCancelled && task.isRunning {
                    try? await Task.sleep(nanoseconds: 10_000_000) // 10ms
                }

                // If cancelled and process is still running, terminate it
                if Task.isCancelled && task.isRunning {
                    task.terminate()
                    logger.info("Screenshot process terminated due to cancellation")
                }
            }

            // Set up completion handler
            task.terminationHandler = { process in
                cancellationHandler.cancel()
                let success = process.terminationStatus == 0
                continuation.resume(returning: success)
            }

            // Launch the process
            task.launch()
        }
    }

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

    // Helper enum for screenshot types
    private enum ScreenshotType {
        case window
        case interactive
        case fullScreen

        var arguments: [String] {
            switch self {
            case .window:
                return ["-cw"] // -c = to clipboard, -w = select window
            case .interactive:
                return ["-ci"] // -c = to clipboard, -i = interactive mode
            case .fullScreen:
                return ["-c"]  // -c = to clipboard (captures full screen by default)
            }
        }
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

