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
    // Define notification observers
    private let selectPhotoObserver = NotificationCenter.default.publisher(for: NSNotification.Name("SelectPhoto"))
    private let captureWindowObserver = NotificationCenter.default.publisher(for: NSNotification.Name("CaptureWindow"))
    private let captureInteractiveObserver = NotificationCenter.default.publisher(for: NSNotification.Name("CaptureInteractive"))
    private let settingsChangedObserver = NotificationCenter.default.publisher(for: NSNotification.Name("InputSettingsChanged"))

    private let logger = Logger(subsystem: "com.wvlen.Atmos", category: "ChatInputView")

    // Computed property for placeholder text
    private var placeholderText: String {
        "Message \(viewModel.currentModel)..."
    }

    init(viewModel: ChatViewModel) {
        self.viewModel = viewModel
        // Load the hide buttons setting when initialized
        _hideInputButtons = State(initialValue: UserDefaults.standard.bool(forKey: "hideInputButtons"))
    }

    var body: some View {
        VStack(spacing: 10) {
            // Error message display
            if let error = screenshotError {
                Text(error)
                    .foregroundColor(.red)
                    .font(.caption)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10)
            }

            // Image preview area
            if !viewModel.selectedImages.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(Array(viewModel.selectedImages.enumerated()), id: \.element) { index, image in
                            ImagePreviewCell(image: image, onRemove: {
                                viewModel.removeImage(at: index)
                            })
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                }
                .frame(height: 100)
                .background(Color.gray.opacity(0.1))
                .cornerRadius(12)
            }

            // Input area with conditional buttons
            if hideInputButtons {
                // Full-width text editor without buttons
                ZStack(alignment: .leading) {
                    TextEditor(text: $viewModel.newMessageText)
                        .font(.body)
                        .frame(minHeight: 14, maxHeight: 100)
                        .textFieldStyle(.plain)
                        .scrollContentBackground(.hidden)
                        .padding(.vertical, 6)
                        .padding(.horizontal, 4)
                        .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 12))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(isDropTargeted ? Color.blue : Color.gray.opacity(0.2), lineWidth: isDropTargeted ? 2 : 1)
                        )
                        .fixedSize(horizontal: false, vertical: true)
                        .scrollIndicators(.hidden)
                        .focused($isFocused)
                        .onDrop(of: [UTType.image.identifier], isTargeted: $isDropTargeted) { providers, _ in
                            return handleDrop(providers: providers)
                        }
                        .onKeyPress(keys: [.return], action: { press in
                            if press.modifiers.contains(.shift) {
                                // Allow default behavior (new line) for Shift+Enter
                                return .ignored
                            } else {
                                // Handle Enter press (send message)
                                if (!viewModel.newMessageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !viewModel.selectedImages.isEmpty) && !viewModel.isProcessing {
                                    Task {
                                        sendMessage()
                                    }
                                }
                                return .handled // Prevent adding a new line
                            }
                        })

                    if viewModel.newMessageText.isEmpty {
                        Text(placeholderText)
                            .foregroundColor(.gray.opacity(0.7))
                            .padding(.leading, 8)
                            .padding(.top, 0)
                            .allowsHitTesting(false)
                    }
                }
            } else {
                // Original layout with buttons
                HStack(alignment: .lastTextBaseline, spacing: 6) {
                    VStack(alignment: .leading, spacing: 2) {
                        ZStack(alignment: .leading) {
                            TextEditor(text: $viewModel.newMessageText)
                                .font(.body)
                                .frame(minHeight: 14, maxHeight: 100)
                                .textFieldStyle(.plain)
                                .scrollContentBackground(.hidden)
                                .padding(.vertical, 6)
                                .padding(.horizontal, 6)
                                .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 12))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12)
                                        .stroke(isDropTargeted ? Color.blue : Color.gray.opacity(0.2), lineWidth: isDropTargeted ? 2 : 1)
                                )
                                .fixedSize(horizontal: false, vertical: true)
                                .scrollIndicators(.hidden)
                                .focused($isFocused)
                                .onDrop(of: [UTType.image.identifier], isTargeted: $isDropTargeted) { providers, _ in
                                    return handleDrop(providers: providers)
                                }
                                .onKeyPress(keys: [.return], action: { press in
                                    if press.modifiers.contains(.shift) {
                                        // Allow default behavior (new line) for Shift+Enter
                                        return .ignored
                                    } else {
                                        // Handle Enter press (send message)
                                        if (!viewModel.newMessageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !viewModel.selectedImages.isEmpty) && !viewModel.isProcessing {
                                            Task {
                                                sendMessage()
                                            }
                                        }
                                        return .handled // Prevent adding a new line
                                    }
                                })

                            if viewModel.newMessageText.isEmpty {
                                Text(placeholderText)
                                    .foregroundColor(.gray.opacity(0.7))
                                    .padding(.leading, 8)
                                    .padding(.top, 0)
                                    .allowsHitTesting(false)
                            }
                        }
                    }

                    // Photo menu button
                    Menu {
                        Button(action: selectImage) {
                            Label("Select Photo", systemImage: "photo")
                        }
                        .keyboardShortcut("p", modifiers: [.command, .shift])

                        Button(action: captureWindow) {
                            Label("Capture Selected Window", systemImage: "macwindow")
                        }
                        .disabled(isCapturingScreenshot)
                        .keyboardShortcut("w", modifiers: [.command, .shift])

                        Button(action: captureInteractive) {
                            Label("Interactive Screenshot", systemImage: "rectangle.dashed")
                        }
                        .disabled(isCapturingScreenshot)
                        .keyboardShortcut("s", modifiers: [.command, .shift])
                    } label: {
                        Image(systemName: "photo")
                            .foregroundColor(colorScheme == .dark ? Color.white : Color.black)
                            .font(.title2)
                            .frame(width: 24, height: 24)
                            .padding(4)
                            .background(
                                Circle()
                                    .fill(Color.white.opacity(0.3))
                                    .frame(width: 28, height: 28)
                                    .shadow(color: Color.black.opacity(0.1), radius: 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .padding(.trailing, -4)
                    .help("Add image (⇧⌘P, ⇧⌘W, ⇧⌘S)")

                    if viewModel.isProcessing {
                        Button(action: stopResponse) {
                            Image(systemName: "stop.circle")
                                .foregroundColor(Color.red)
                                .font(.title2)
                                .frame(width: 24, height: 24)
                                .padding(4)
                                .background(
                                    Circle()
                                        .fill(Color.white.opacity(0.3))
                                        .frame(width: 28, height: 28)
                                        .shadow(color: Color.black.opacity(0.1), radius: 1)
                                )
                        }
                        .buttonStyle(.plain)
                        .help("Stop generating")
                    } else {
                        Button(action: sendMessage) {
                            Image(systemName: "arrow.up.circle.fill")
                                .foregroundColor(colorScheme == .dark ? Color.white : Color.black)
                                .font(.title2)
                                .frame(width: 24, height: 24)
                                .padding(4)
                                .background(
                                    Circle()
                                        .fill(Color.white.opacity(0.3))
                                        .frame(width: 28, height: 28)
                                        .shadow(color: Color.black.opacity(0.1), radius: 1)
                                )
                        }
                        .buttonStyle(.plain)
                        .disabled(viewModel.newMessageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && viewModel.selectedImages.isEmpty)
                        .help("Send message")
                    }
                }
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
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
            } catch let error as ScreenshotService.ScreenshotError where error == .clipboardEmpty {
                // Only log clipboard empty errors, don't show in UI
                logger.error("Window capture error: \(error.localizedDescription)")
                isCapturingScreenshot = false
            } catch let error as ScreenshotService.ScreenshotError {
                screenshotError = error.errorDescription
                isCapturingScreenshot = false
                logger.error("Window capture error: \(error.localizedDescription)")
            } catch {
                screenshotError = "Failed to capture window: \(error.localizedDescription)"
                isCapturingScreenshot = false
                logger.error("Window capture failed: \(error.localizedDescription)")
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
            } catch let error as ScreenshotService.ScreenshotError where error == .clipboardEmpty {
                // Only log clipboard empty errors, don't show in UI
                logger.error("Interactive capture error: \(error.localizedDescription)")
                isCapturingScreenshot = false
            } catch let error as ScreenshotService.ScreenshotError {
                screenshotError = error.errorDescription
                isCapturingScreenshot = false
                logger.error("Interactive capture error: \(error.localizedDescription)")
            } catch {
                screenshotError = "Failed to capture screenshot: \(error.localizedDescription)"
                isCapturingScreenshot = false
                logger.error("Interactive capture failed: \(error.localizedDescription)")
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

struct ImagePreviewCell: View {
    let image: NSImage
    let onRemove: () -> Void
    @State private var showPreview = false

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Image(nsImage: image)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 80, height: 80)
                .cornerRadius(8)
                .clipped()
                .onTapGesture {
                    showPreview = true
                }
                .popover(isPresented: $showPreview, arrowEdge: .bottom) {
                    ImagePreviewPopover(image: image)
                }

            Button(action: onRemove) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundColor(.white)
                    .background(Color.black.opacity(0.6))
                    .clipShape(Circle())
            }
            .buttonStyle(BorderlessButtonStyle())
            .padding(4)
        }
    }
}

#Preview {
    ChatInputView(viewModel: ChatViewModel())
        .padding()
}
