//
//  ScreenshotService.swift
//  Tomo
//

import Foundation
import os
import OSLog
import SwiftUI

@MainActor
class ScreenshotService: ObservableObject {
    private let logger = Logger(subsystem: AppConfig.loggingSubsystem, category: "ScreenshotService")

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
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("tomo-screenshot-\(UUID().uuidString)")
            .appendingPathExtension("png")
        defer { try? FileManager.default.removeItem(at: outputURL) }

        // Check if already cancelled before starting
        try Task.checkCancellation()

        let success = await withTaskCancellationHandler {
            // The actual screenshot operation
            await executeScreenshotCommand(type: type, outputURL: outputURL)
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
                throw ScreenshotError.interactiveCaptureFailed
            case .fullScreen:
                throw ScreenshotError.fullScreenCaptureFailed
            }
        }

        // Check cancellation before reading the captured image
        try Task.checkCancellation()

        guard let data = try? Data(contentsOf: outputURL),
              let image = NSImage(data: data),
              image.isValid
        else {
            throw ScreenshotError.captureOutputMissing
        }

        return image
    }

    // Execute the actual screencapture command with cancellation support
    private func executeScreenshotCommand(type: ScreenshotType, outputURL: URL) async -> Bool {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        task.arguments = type.arguments(outputURL: outputURL)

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

    // Helper enum for screenshot types
    private enum ScreenshotType {
        case window
        case interactive
        case fullScreen

        func arguments(outputURL: URL) -> [String] {
            switch self {
            case .window:
                return ["-w", outputURL.path]
            case .interactive:
                return ["-i", outputURL.path]
            case .fullScreen:
                return [outputURL.path]
            }
        }
    }

    enum ScreenshotError: Error, LocalizedError {
        case windowCaptureFailed
        case captureOutputMissing
        case interactiveCaptureFailed
        case fullScreenCaptureFailed

        var errorDescription: String? {
            switch self {
            case .windowCaptureFailed:
                return "Failed to capture window"
            case .captureOutputMissing:
                return "The captured image could not be read"
            case .interactiveCaptureFailed:
                return "Failed to capture interactive screenshot"
            case .fullScreenCaptureFailed:
                return "Failed to capture full screen"
            }
        }
    }
}
