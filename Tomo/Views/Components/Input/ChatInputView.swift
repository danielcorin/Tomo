//
//  ChatInputView.swift
//  Tomo
//
//  Created by AI on 4/15/25.
//

import SwiftUI
import UniformTypeIdentifiers
import OSLog

struct ChatInputView: View {
    @ObservedObject var viewModel: ChatViewModel
    @FocusState private var isFocused: Bool
    @State private var isDropTargeted = false
    @State private var hideInputButtons = false
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var providerManager: ProviderConfigurationManager
    private let logger = Logger(subsystem: "com.wvlen.Tomo", category: "ChatInputView")

    // Constants
    private let buttonsContainerWidth: CGFloat = 56

    // Computed placeholder text that includes the model name
    private var placeholderText: String {
        let modelName = viewModel.selectedModelName
        return modelName.isEmpty ? "Type a message..." : "Message \(modelName)..."
    }

    init(viewModel: ChatViewModel) {
        self.viewModel = viewModel
        // Load the hide buttons setting when initialized
        _hideInputButtons = State(initialValue: UserDefaults.standard.bool(forKey: "hideInputButtons"))
    }

    var body: some View {
        VStack(spacing: 0) {
            // Screenshot helper - handles screenshot capture and error display
            ScreenshotHelperView(viewModel: viewModel, isFocused: $isFocused)

            // Image and text preview area
            AttachmentsPreviewView(viewModel: viewModel)

            // Input area with conditional buttons
            if hideInputButtons {
                // Full-width text editor without buttons
                ZStack {
                    InputTextEditorView(
                        text: $viewModel.newMessageText,
                        isFocused: $isFocused,
                        isDropTargeted: $isDropTargeted,
                        isProcessing: viewModel.isProcessing,
                        isDisabled: providerManager.providers.isEmpty,
                        onSend: sendMessage,
                        onDrop: handleDrop,
                        onPaste: handlePaste,
                        onCopyLastMessage: copyLastAssistantMessage,
                        trailingPadding: DesignSystem.Spacing.base.rawValue,
                        hasImages: !viewModel.selectedImages.isEmpty,
                        placeholder: placeholderText
                    )
                }
                .background(.ultraThinMaterial)
                .cornerRadius(DesignSystem.Radius.base)
                .overlay(
                    RoundedRectangle(cornerRadius: DesignSystem.Radius.base.rawValue, style: .continuous)
                        .stroke(
                            isDropTargeted ? DesignSystem.Colors.info : DesignSystem.Colors.border,
                            lineWidth: isDropTargeted ? DesignSystem.Layout.highlightedStrokeWidth : DesignSystem.Layout.defaultStrokeWidth
                        )
                )
            } else {
                // Slim layout with buttons
                ZStack(alignment: .bottomTrailing) {
                    // Text editor
                    InputTextEditorView(
                        text: $viewModel.newMessageText,
                        isFocused: $isFocused,
                        isDropTargeted: $isDropTargeted,
                        isProcessing: viewModel.isProcessing,
                        isDisabled: providerManager.providers.isEmpty,
                        onSend: sendMessage,
                        onDrop: handleDrop,
                        onPaste: handlePaste,
                        onCopyLastMessage: copyLastAssistantMessage,
                        trailingPadding: buttonsContainerWidth,
                        hasImages: !viewModel.selectedImages.isEmpty,
                        placeholder: placeholderText
                    )

                    // Buttons container - align bottom
                    HStack(spacing: DesignSystem.Spacing.small.rawValue) {
                        Spacer()

                        // Photo menu button
                        ImageMenuButtonView(onSelectImage: selectImage)

                        // Send/Stop button
                        SendButtonView(
                            isProcessing: viewModel.isProcessing,
                            isInputEmpty: viewModel.newMessageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && viewModel.selectedImages.isEmpty,
                            isDisabled: providerManager.providers.isEmpty,
                            onSend: sendMessage,
                            onStop: stopResponse
                        )
                    }
                    .paddingHorizontal(DesignSystem.Spacing.base)
                    .paddingVertical(DesignSystem.Spacing.xs)
                    // This positions the buttons at the bottom
                    .alignmentGuide(.bottom) { d in d[.bottom] }
                }
                .background(.ultraThinMaterial)
                .cornerRadius(DesignSystem.Radius.base)
                .overlay(
                    RoundedRectangle(cornerRadius: DesignSystem.Radius.base.rawValue, style: .continuous)
                        .stroke(
                            isDropTargeted ? DesignSystem.Colors.info : DesignSystem.Colors.border,
                            lineWidth: isDropTargeted ? DesignSystem.Layout.highlightedStrokeWidth : DesignSystem.Layout.defaultStrokeWidth
                        )
                )
            }
        }
        // File picker helper (invisible component that handles file selection)
        .overlay(
            FilePickerHelper(viewModel: viewModel)
        )
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("InputSettingsChanged"))) { _ in
            // Update the setting when settings change
            hideInputButtons = UserDefaults.standard.bool(forKey: "hideInputButtons")
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("FocusTextInput"))) { _ in
            // Focus the text editor when the FocusTextInput notification is received
            // Use a slight delay to ensure the window is active
            DispatchQueue.main.asyncAfter(deadline: .now() + DesignSystem.Duration.fast.rawValue) {
                isFocused = true
            }
        }
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        return FilePickerHelper(viewModel: viewModel).handleDrop(providers: providers)
    }

    private func handlePaste() -> Bool {
        let pasteboard = NSPasteboard.general

        // Check if there's an image in the pasteboard
        guard pasteboard.canReadItem(withDataConformingToTypes: NSImage.imageTypes) else {
            return false
        }

        guard let image = NSImage(pasteboard: pasteboard) else {
            return false
        }

        // Only handle valid images
        guard image.isValid else {
            return false
        }

        // Add the image to the view model
        let sourceApp = NSWorkspace.shared.frontmostApplication?.localizedName ?? "Pasteboard"
        viewModel.addImage(image, sourceApp: sourceApp)

        logger.info("Image pasted and added to attachments from \(sourceApp)")

        return true
    }

    private func selectImage() {
        NotificationCenter.default.post(name: NSNotification.Name("SelectPhoto"), object: nil)
    }

    private func sendMessage() {
        guard !providerManager.providers.isEmpty else {
            return
        }
        viewModel.sendMessage()
    }

    private func stopResponse() {
        viewModel.truncateResponse()
    }

    private func copyLastAssistantMessage() {
        // Find the last assistant message
        if let lastAssistantMessage = viewModel.messages.last(where: { $0.role == .assistant }) {
            // Copy the message content to the clipboard
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(lastAssistantMessage.content, forType: .string)
        }
    }
}

#Preview {
    ChatInputView(viewModel: ChatViewModel())
        .environmentObject(AppState.shared)
        .environmentObject(ProviderConfigurationManager.shared)
        .padding(DesignSystem.Spacing.medium)
}
