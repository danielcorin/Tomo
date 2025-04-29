//
//  ChatInputView.swift
//  Atmos
//
//  Created by AI on 4/15/25.
//

import SwiftUI
import UniformTypeIdentifiers
import OSLog

struct ChatInputView: View {
    @ObservedObject var viewModel: ChatViewModel
    @FocusState private var isFocused: Bool
    @Environment(\.colorScheme) private var colorScheme
    @State private var isDropTargeted = false
    @StateObject private var screenshotService = ScreenshotService()
    @State private var isCapturingScreenshot = false
    @State private var screenshotError: String?
    @State private var showingImageMenu = false
    @State private var hideInputButtons = false
    @EnvironmentObject private var appState: AppState
    // Define notification observers
    private let selectPhotoObserver = NotificationCenter.default.publisher(for: NSNotification.Name("SelectPhoto"))
    private let captureWindowObserver = NotificationCenter.default.publisher(for: NSNotification.Name("CaptureWindow"))
    private let captureInteractiveObserver = NotificationCenter.default.publisher(for: NSNotification.Name("CaptureInteractive"))
    private let settingsChangedObserver = NotificationCenter.default.publisher(for: NSNotification.Name("InputSettingsChanged"))
    private let focusTextInputObserver = NotificationCenter.default.publisher(for: NSNotification.Name("FocusTextInput"))

    private let logger = Logger(subsystem: "com.wvlen.Atmos", category: "ChatInputView")

    init(viewModel: ChatViewModel) {
        self.viewModel = viewModel
        // Load the hide buttons setting when initialized
        _hideInputButtons = State(initialValue: UserDefaults.standard.bool(forKey: "hideInputButtons"))
    }

    var body: some View {
        VStack(spacing: 0) {
            // Error message display
            if let error = screenshotError {
                Text(error)
                    .foregroundColor(.red)
                    .font(.caption)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10)
            }

            // Image and text preview area
            if !viewModel.selectedImages.isEmpty || !viewModel.selectedTexts.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    ScrollViewReader { scrollProxy in
                        HStack(spacing: 10) {
                            // Create a combined array of elements to display
                            let combinedElements = viewModel.getCombinedPreviewElements()

                            // Display in reverse order to show newest items on the left
                            // Add an anchor at the beginning since newest items appear first in the HStack
                            Color.clear
                                .frame(width: 1, height: 1)
                                .id("startAnchor")

                            ForEach(combinedElements) { element in
                                switch element.type {
                                case .image:
                                    if let imageIndex = element.index, imageIndex < viewModel.selectedImages.count {
                                        ImagePreviewCell(image: viewModel.selectedImages[imageIndex], onRemove: {
                                            viewModel.removeImage(at: imageIndex)
                                        })
                                    }
                                case .text:
                                    if let textIndex = element.index, textIndex < viewModel.selectedTexts.count {
                                        TextPreviewCell(capturedText: viewModel.selectedTexts[textIndex], onRemove: {
                                            viewModel.removeCapturedText(at: textIndex)
                                        })
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .onChange(of: viewModel.selectedImages.count) { _, _ in
                            withAnimation {
                                scrollProxy.scrollTo("startAnchor", anchor: .leading)
                            }
                        }
                        .onChange(of: viewModel.selectedTexts.count) { _, _ in
                            withAnimation {
                                scrollProxy.scrollTo("startAnchor", anchor: .leading)
                            }
                        }
                        .onAppear {
                            withAnimation {
                                scrollProxy.scrollTo("startAnchor", anchor: .leading)
                            }
                        }
                    }
                }
                .frame(height: 100)
                .background(Color.gray.opacity(0.1))
                .cornerRadius(0)
            }

            // Input area with conditional buttons
            if hideInputButtons {
                // Full-width text editor without buttons
                ZStack {
                    InputTextEditor(
                        text: $viewModel.newMessageText,
                        isFocused: $isFocused,
                        isDropTargeted: $isDropTargeted,
                        isProcessing: viewModel.isProcessing,
                        onSend: sendMessage,
                        onDrop: handleDrop,
                        trailingPadding: 8,
                        hasImages: !viewModel.selectedImages.isEmpty
                    )
                }
                .background(.ultraThinMaterial)
                .cornerRadius(0)
                .overlay(
                    Rectangle()
                        .stroke(isDropTargeted ? Color.blue : Color.gray.opacity(0.2), lineWidth: isDropTargeted ? 2 : 1)
                )
            } else {
                // Slim layout with buttons
                ZStack(alignment: .bottomTrailing) {
                    // Text editor
                    InputTextEditor(
                        text: $viewModel.newMessageText,
                        isFocused: $isFocused,
                        isDropTargeted: $isDropTargeted,
                        isProcessing: viewModel.isProcessing,
                        onSend: sendMessage,
                        onDrop: handleDrop,
                        trailingPadding: 56,
                        hasImages: !viewModel.selectedImages.isEmpty
                    )

                    // Buttons container - align bottom
                    HStack(spacing: 6) {
                        Spacer()

                        // Photo menu button
                        Menu {
                            Button(action: selectImage) {
                                Label("Add File", systemImage: "plus")
                            }
                            .keyboardShortcut("p", modifiers: [.command, .shift])
                        } label: {
                            Image(systemName: "plus")
                                .foregroundColor(colorScheme == .dark ? Color.white : Color.black)
                                .font(.system(size: 12))
                                .frame(width: 24, height: 24)
                                .background(Color.gray.opacity(0.2))
                                .cornerRadius(8)
                        }
                        .buttonStyle(.plain)
                        .help("Add image (⇧⌘P)")

                        // Send/Stop button
                        if viewModel.isProcessing {
                            Button(action: stopResponse) {
                                Image(systemName: "stop.circle")
                                    .foregroundColor(Color.red)
                                    .font(.system(size: 12))
                                    .frame(width: 24, height: 24)
                                    .background(Color.gray.opacity(0.2))
                                    .cornerRadius(8)
                            }
                            .buttonStyle(.plain)
                            .help("Stop generating")
                        } else {
                            Button(action: sendMessage) {
                                Image(systemName: "arrow.up.circle.fill")
                                    .foregroundColor(colorScheme == .dark ? Color.white : Color.black)
                                    .font(.system(size: 12))
                                    .frame(width: 24, height: 24)
                                    .background(Color.gray.opacity(0.2))
                                    .cornerRadius(8)
                            }
                            .buttonStyle(.plain)
                            .disabled(viewModel.newMessageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && viewModel.selectedImages.isEmpty)
                            .help("Send message")
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    // This positions the buttons at the bottom
                    .alignmentGuide(.bottom) { d in d[.bottom] }
                }
                .background(.ultraThinMaterial)
                .cornerRadius(0)
                .overlay(
                    RoundedRectangle(cornerRadius: 0)
                        .stroke(isDropTargeted ? Color.blue : Color.gray.opacity(0.2), lineWidth: isDropTargeted ? 2 : 1)
                )
            }
        }
        .onReceive(selectPhotoObserver) { _ in
            selectImage()
        }
        .onReceive(captureWindowObserver) { _ in
            captureWindow()
        }
        .onReceive(captureInteractiveObserver) { _ in
            captureInteractive()
        }
        .onReceive(settingsChangedObserver) { _ in
            // Update the setting when settings change
            hideInputButtons = UserDefaults.standard.bool(forKey: "hideInputButtons")
        }
        .onReceive(focusTextInputObserver) { _ in
            // Focus the text editor when the FocusTextInput notification is received
            // Use a slight delay to ensure the window is active
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                isFocused = true
            }
        }
    }

    private func captureWindow() {
        // Clear any previous errors
        screenshotError = nil
        isCapturingScreenshot = true

        Task {
            do {
                // No delay needed here as the system UI will handle the window selection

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
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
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
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    isFocused = true
                }
            } catch {
                screenshotError = "Failed to capture window: \(error.localizedDescription)"
                isCapturingScreenshot = false
                logger.error("Window capture failed: \(error.localizedDescription)")

                // Make the app visible for error display
                appState.makeVisible()

                // Focus the chat input with a slight delay to ensure the window is fully visible
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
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
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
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
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    isFocused = true
                }
            } catch {
                screenshotError = "Failed to capture screenshot: \(error.localizedDescription)"
                isCapturingScreenshot = false
                logger.error("Interactive capture failed: \(error.localizedDescription)")

                // Make the app visible for error display
                appState.makeVisible()

                // Focus the chat input with a slight delay to ensure the window is fully visible
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    isFocused = true
                }
            }
        }
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        let found = providers.first { provider in
            provider.canLoadObject(ofClass: NSImage.self)
        }

        if let provider = found {
            _ = provider.loadObject(ofClass: NSImage.self) { image, error in
                if let image = image as? NSImage {
                    DispatchQueue.main.async {
                        viewModel.addImage(image)
                    }
                }
            }
            return true
        }
        return false
    }

    private func selectImage() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowedContentTypes = [UTType.image]

        panel.begin { response in
            if response == .OK {
                for url in panel.urls {
                    if let image = NSImage(contentsOf: url) {
                        viewModel.addImage(image)
                    }
                }
            }
        }
    }

    private func sendMessage() {
        viewModel.sendMessage()
    }

    private func stopResponse() {
        viewModel.truncateResponse()
    }
}

// Extracted reusable TextEditor component
private struct InputTextEditor: View {
    @Binding var text: String
    @FocusState.Binding var isFocused: Bool
    @Binding var isDropTargeted: Bool
    var isProcessing: Bool
    var onSend: () -> Void
    var onDrop: ([NSItemProvider]) -> Bool
    var trailingPadding: CGFloat
    var hasImages: Bool = false
    var placeholder: String = "Type a message..."

    var body: some View {
        ZStack(alignment: .topLeading) {
            if text.isEmpty {
                Text(placeholder)
                    .foregroundColor(.gray)
                    .font(.body)
                    .padding(.vertical, 8)
                    .padding(.horizontal, 8)
                    .padding(.leading, 6)
                    .allowsHitTesting(false)
            }

            TextEditor(text: $text)
                .font(.body)
                .frame(minHeight: 16, maxHeight: 100)
                .textFieldStyle(.plain)
                .scrollContentBackground(.hidden)
                .padding(.vertical, 8)
                .padding(.horizontal, 8)
                .padding(.trailing, trailingPadding)
                .background(Color.gray.opacity(0.15))
                .cornerRadius(0)
                .fixedSize(horizontal: false, vertical: true)
                .scrollIndicators(.hidden)
                .focused($isFocused)
                .onDrop(of: [UTType.image.identifier], isTargeted: $isDropTargeted) { providers, _ in
                    return onDrop(providers)
                }
                .onKeyPress(keys: [.return], action: { press in
                    if press.modifiers.contains(.shift) {
                        // Allow default behavior (new line) for Shift+Enter
                        return .ignored
                    } else {
                        // Handle Enter press (send message)
                        if (!text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || hasImages) && !isProcessing {
                            onSend()
                        }
                        return .handled // Prevent adding a new line
                    }
                })
        }
    }
}


#Preview {
    ChatInputView(viewModel: ChatViewModel())
        .padding()
}
