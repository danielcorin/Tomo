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
    @FocusState.Binding var isFocused: Bool
    @EnvironmentObject private var appState: AppState

    private let logger = Logger(subsystem: "com.wvlen.Tomo", category: "ScreenshotHelperView")

    var body: some View {
        ErrorMessageView(errorMessage: screenshotError)
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("CaptureWindow"))) { _ in
                captureWindow()
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("CaptureInteractive"))) { _ in
                captureInteractive()
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("CaptureFullScreen"))) { _ in
                captureFullScreen()
            }
            .animate(DesignSystem.Duration.standard, value: screenshotError)
    }

    private func captureWindow() {
        // Clear any previous errors
        screenshotError = nil
        isCapturingScreenshot = true

        Task {
            do {
                // Capture the selected window
                let screenshot = try await screenshotService.captureSelectedWindow()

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
            } catch let error as ScreenshotService.ScreenshotError where error == .clipboardEmpty {
                // Only log clipboard empty errors, don't show in UI
                logger.error("Window capture error: \(error.localizedDescription)")
                isCapturingScreenshot = false
            } catch let error as ScreenshotService.ScreenshotError {
                screenshotError = error.errorDescription
                isCapturingScreenshot = false
                logger.error("Window capture error: \(error.localizedDescription)")

                // Make the app visible for error display
                appState.makeVisible()

                // Focus the chat input with a slight delay to ensure the window is fully visible
                DispatchQueue.main.asyncAfter(deadline: .now() + DesignSystem.Duration.fast.rawValue) {
                    isFocused = true
                }
            } catch {
                screenshotError = "Failed to capture window: \(error.localizedDescription)"
                isCapturingScreenshot = false
                logger.error("Window capture failed: \(error.localizedDescription)")

                // Make the app visible for error display
                appState.makeVisible()

                // Focus the chat input with a slight delay to ensure the window is fully visible
                DispatchQueue.main.asyncAfter(deadline: .now() + DesignSystem.Duration.fast.rawValue) {
                    isFocused = true
                }
            }
        }
    }

    private func captureInteractive() {
        // Clear any previous errors
        screenshotError = nil
        isCapturingScreenshot = true

        Task {
            do {
                // Capture an interactive screenshot
                let screenshot = try await screenshotService.captureInteractiveScreenshot()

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
            } catch let error as ScreenshotService.ScreenshotError where error == .clipboardEmpty {
                // Only log clipboard empty errors, don't show in UI
                logger.error("Interactive capture error: \(error.localizedDescription)")
                isCapturingScreenshot = false
            } catch let error as ScreenshotService.ScreenshotError {
                screenshotError = error.errorDescription
                isCapturingScreenshot = false
                logger.error("Interactive capture error: \(error.localizedDescription)")

                // Make the app visible for error display
                appState.makeVisible()

                // Focus the chat input with a slight delay to ensure the window is fully visible
                DispatchQueue.main.asyncAfter(deadline: .now() + DesignSystem.Duration.fast.rawValue) {
                    isFocused = true
                }
            } catch {
                screenshotError = "Failed to capture screenshot: \(error.localizedDescription)"
                isCapturingScreenshot = false
                logger.error("Interactive capture failed: \(error.localizedDescription)")

                // Make the app visible for error display
                appState.makeVisible()

                // Focus the chat input with a slight delay to ensure the window is fully visible
                DispatchQueue.main.asyncAfter(deadline: .now() + DesignSystem.Duration.fast.rawValue) {
                    isFocused = true
                }
            }
        }
    }

    private func captureFullScreen() {
        // Clear any previous errors
        screenshotError = nil
        isCapturingScreenshot = true

        Task {
            do {
                // Capture the full screen
                let screenshot = try await screenshotService.captureFullScreen()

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
            } catch let error as ScreenshotService.ScreenshotError where error == .clipboardEmpty {
                // Only log clipboard empty errors, don't show in UI
                logger.error("Full screen capture error: \(error.localizedDescription)")
                isCapturingScreenshot = false
            } catch let error as ScreenshotService.ScreenshotError {
                screenshotError = error.errorDescription
                isCapturingScreenshot = false
                logger.error("Full screen capture error: \(error.localizedDescription)")

                // Make the app visible for error display
                appState.makeVisible()

                // Focus the chat input with a slight delay to ensure the window is fully visible
                DispatchQueue.main.asyncAfter(deadline: .now() + DesignSystem.Duration.fast.rawValue) {
                    isFocused = true
                }
            } catch {
                screenshotError = "Failed to capture full screen: \(error.localizedDescription)"
                isCapturingScreenshot = false
                logger.error("Full screen capture failed: \(error.localizedDescription)")

                // Make the app visible for error display
                appState.makeVisible()

                // Focus the chat input with a slight delay to ensure the window is fully visible
                DispatchQueue.main.asyncAfter(deadline: .now() + DesignSystem.Duration.fast.rawValue) {
                    isFocused = true
                }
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
