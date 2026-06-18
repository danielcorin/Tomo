//
//  ScreenshotService.swift
//  Tomo
//
//  Created by AI on 8/25/24.
//

import Foundation
import os
import OSLog
import SwiftUI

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
            await executeScreenshotCommand(type: type)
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
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        task.arguments = type.arguments

        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                let hasResumed = OSAllocatedUnfairLock(initialState: false)
                let resumeOnce: (Bool) -> Void = { success in
                    let shouldResume = hasResumed.withLock { resumed -> Bool in
                        guard !resumed else { return false }
                        resumed = true
                        return true
                    }
                    if shouldResume {
                        continuation.resume(returning: success)
                    }
                }

                task.terminationHandler = { process in
                    resumeOnce(process.terminationStatus == 0)
                }

                do {
                    try task.run()
                } catch {
                    self.logger.error("Failed to launch screencapture: \(error.localizedDescription)")
                    resumeOnce(false)
                }
            }
        } onCancel: {
            if task.isRunning {
                task.terminate()
            }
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
                return ["-c"] // -c = to clipboard (captures full screen by default)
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
