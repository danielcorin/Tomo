//
//  ChatInputView.swift
//  Tomo
//

import OSLog
import SwiftUI
import UniformTypeIdentifiers

struct ChatInputView: View {
    @ObservedObject var viewModel: ChatViewModel
    @FocusState private var isFocused: Bool
    @State private var hideInputButtons = false
    @AppStorage("showEffortSelector") private var showEffortSelector = true
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var providerManager: ProviderConfigurationManager
    private let logger = Logger(subsystem: AppConfig.loggingSubsystem, category: "ChatInputView")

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

            if showEffortSelector && !viewModel.isProcessing {
                EffortPicker()
            }

            // Input area with conditional buttons
            if hideInputButtons {
                // Full-width text editor without buttons
                ZStack {
                    InputTextEditorView(
                        text: $viewModel.newMessageText,
                        isFocused: $isFocused,
                        isProcessing: viewModel.isProcessing,
                        isDisabled: providerManager.providers.isEmpty,
                        onSend: sendMessage,
                        onPaste: handlePaste,
                        onCopyLastMessage: copyLastAssistantMessage,
                        trailingPadding: DesignSystem.Spacing.base.rawValue,
                        hasAttachments: !viewModel.selectedImageAttachments.isEmpty || !viewModel.selectedTexts.isEmpty,
                        placeholder: placeholderText
                    )
                }
                .conditionalMaterial(.ultraThinMaterial)
                .cornerRadius(DesignSystem.Radius.base)
                .overlay(
                    RoundedRectangle(cornerRadius: DesignSystem.Radius.base.rawValue, style: .continuous)
                        .stroke(
                            DesignSystem.Colors.border,
                            lineWidth: DesignSystem.Layout.defaultStrokeWidth
                        )
                )
            } else {
                // Slim layout with buttons
                ZStack(alignment: .bottomTrailing) {
                    // Text editor
                    InputTextEditorView(
                        text: $viewModel.newMessageText,
                        isFocused: $isFocused,
                        isProcessing: viewModel.isProcessing,
                        isDisabled: providerManager.providers.isEmpty,
                        onSend: sendMessage,
                        onPaste: handlePaste,
                        onCopyLastMessage: copyLastAssistantMessage,
                        trailingPadding: buttonsContainerWidth,
                        hasAttachments: !viewModel.selectedImageAttachments.isEmpty || !viewModel.selectedTexts.isEmpty,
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
                            isInputEmpty: !ChatInputTextMetrics.hasSendableContent(
                                viewModel.newMessageText,
                                hasAttachments: !viewModel.selectedImageAttachments.isEmpty ||
                                    !viewModel.selectedTexts.isEmpty
                            ),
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
                .conditionalMaterial(.ultraThinMaterial)
                .cornerRadius(DesignSystem.Radius.base)
                .overlay(
                    RoundedRectangle(cornerRadius: DesignSystem.Radius.base.rawValue, style: .continuous)
                        .stroke(
                            DesignSystem.Colors.border,
                            lineWidth: DesignSystem.Layout.defaultStrokeWidth
                        )
                )
            }
        }
        // File picker helper (invisible component that handles file selection)
        .overlay(
            FilePickerHelper(viewModel: viewModel)
        )
        // The picker may initially be empty, so refresh from the visible composer.
        .task(id: providerManager.selectedProvider?.id) {
            await providerManager.refreshModelCapabilities()
        }
        .onReceive(NotificationCenter.default.publisher(for: .inputSettingsChanged)) { _ in
            // Update the setting when settings change
            hideInputButtons = UserDefaults.standard.bool(forKey: "hideInputButtons")
        }
        .onReceive(NotificationCenter.default.publisher(for: .focusTextInput)) { _ in
            // Focus the text editor when the FocusTextInput notification is received
            // Use a slight delay to ensure the window is active
            FocusCoordinator.afterDelay(.fast) {
                isFocused = true
            }
        }
    }

    private func handlePaste() -> Bool {
        let pasteboard = NSPasteboard.general

        if pasteboard.canReadItem(withDataConformingToTypes: NSImage.imageTypes),
           let image = NSImage(pasteboard: pasteboard),
           image.isValid {
            let sourceApp = NSWorkspace.shared.frontmostApplication?.localizedName ?? "Pasteboard"
            viewModel.addImage(image, sourceApp: sourceApp)

            logger.info("Image pasted and added to attachments from \(sourceApp)")
            return true
        }

        guard let pastedText = pasteboard.string(forType: .string),
              ChatInputTextMetrics.shouldAttachPastedText(pastedText)
        else {
            return false
        }

        viewModel.addCapturedText(CapturedText(
            text: pastedText,
            sourceApp: "Pasteboard",
            bundleIdentifier: nil,
            timestamp: Date()
        ))

        logger.info("Large text paste added as an attachment (\(pastedText.utf8.count) bytes)")
        return true
    }

    private func selectImage() {
        NotificationCenter.default.post(name: .selectPhoto, object: nil)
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
