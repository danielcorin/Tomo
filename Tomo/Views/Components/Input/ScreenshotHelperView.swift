//
//  ScreenshotHelperView.swift
//  Tomo
//
//  Created by AI on 4/15/25.
//

import SwiftUI
import OSLog

struct ScreenshotHelperView: View {
    @ObservedObject var viewModel: ChatViewModel
    @StateObject private var screenshotService = ScreenshotService()
    @State private var isCapturingScreenshot = false
    @State private var screenshotError: String?
    @State private var activeScreenshotTask: Task<Void, Never>?
    @FocusState.Binding var isFocused: Bool
    @EnvironmentObject private var appState: AppState

    private let logger = Logger(subsystem: "com.wvlen.Tomo", category: "ScreenshotHelperView")

    var body: some View {
        ErrorMessageView(errorMessage: screenshotError)
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("CaptureWindow"))) { _ in
                performScreenshotCapture(type: .window)
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("CaptureInteractive"))) { _ in
                performScreenshotCapture(type: .interactive)
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("CaptureFullScreen"))) { _ in
                performScreenshotCapture(type: .fullScreen)
            }
            .animate(DesignSystem.Duration.standard, value: screenshotError)
            .onDisappear {
                cancelActiveCapture()
            }
    }

    private func performScreenshotCapture(type: ScreenshotType) {
        // If already capturing, silently ignore the request
        guard !isCapturingScreenshot else {
            return
        }

        // Clear any previous errors and start capturing
        screenshotError = nil
        isCapturingScreenshot = true

        // Create a unified cancellable task
        activeScreenshotTask = Task {
            do {
                let screenshot: NSImage

                // Check for cancellation before starting
                try Task.checkCancellation()

                // Perform the appropriate capture based on type
                switch type {
                case .window:
                    screenshot = try await screenshotService.captureSelectedWindow()
                case .interactive:
                    screenshot = try await screenshotService.captureInteractiveScreenshot()
                case .fullScreen:
                    screenshot = try await screenshotService.captureFullScreen()
                }

                // Check for cancellation before updating UI
                try Task.checkCancellation()

                // Update the UI on the main thread (we're already on MainActor)
                viewModel.addImage(screenshot)

                // Clear the pasteboard after capturing the image
                NSPasteboard.general.clearContents()

                isCapturingScreenshot = false

                // Make the app visible after capture is complete
                appState.makeVisible()

                // Focus the chat input with a slight delay to ensure the window is fully visible
                DispatchQueue.main.asyncAfter(deadline: .now() + DesignSystem.Duration.fast.rawValue) {
                    isFocused = true
                }

            } catch is CancellationError {
                // Handle cancellation gracefully
                logger.info("Screenshot capture was cancelled")
                isCapturingScreenshot = false

            } catch let error as ScreenshotService.ScreenshotError where error == .clipboardEmpty {
                // Only log clipboard empty errors, don't show in UI
                logger.error("\(type.rawValue) capture error: \(error.localizedDescription)")
                isCapturingScreenshot = false

            } catch let error as ScreenshotService.ScreenshotError {
                screenshotError = error.errorDescription
                isCapturingScreenshot = false
                logger.error("\(type.rawValue) capture error: \(error.localizedDescription)")

                // Make the app visible for error display
                appState.makeVisible()

                // Focus the chat input with a slight delay to ensure the window is fully visible
                DispatchQueue.main.asyncAfter(deadline: .now() + DesignSystem.Duration.fast.rawValue) {
                    isFocused = true
                }

            } catch {
                screenshotError = "Failed to capture \(type.displayName): \(error.localizedDescription)"
                isCapturingScreenshot = false
                logger.error("\(type.rawValue) capture failed: \(error.localizedDescription)")

                // Make the app visible for error display
                appState.makeVisible()

                // Focus the chat input with a slight delay to ensure the window is fully visible
                DispatchQueue.main.asyncAfter(deadline: .now() + DesignSystem.Duration.fast.rawValue) {
                    isFocused = true
                }
            }
        }
    }

    private func cancelActiveCapture() {
        // Cancel the view-level task
        activeScreenshotTask?.cancel()
        activeScreenshotTask = nil

        // Reset capturing state
        isCapturingScreenshot = false
    }

    // Helper enum for screenshot types
    private enum ScreenshotType: String, CaseIterable {
        case window = "window"
        case interactive = "interactive"
        case fullScreen = "fullScreen"

        var displayName: String {
            switch self {
            case .window:
                return "window"
            case .interactive:
                return "screenshot"
            case .fullScreen:
                return "full screen"
            }
        }
    }
}

#Preview {
    struct PreviewWrapper: View {
        @StateObject private var viewModel = ChatViewModel()
        @FocusState private var isFocused: Bool

        var body: some View {
            ScreenshotHelperView(viewModel: viewModel, isFocused: $isFocused)
                .environmentObject(AppState.shared)
        }
    }

    return PreviewWrapper()
}
