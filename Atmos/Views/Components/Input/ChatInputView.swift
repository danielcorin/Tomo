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
    @State private var isDropTargeted = false
    @State private var hideInputButtons = false
    @EnvironmentObject private var appState: AppState
    private let cornerRadius: CGFloat = 12

    private let logger = Logger(subsystem: "com.wvlen.Atmos", category: "ChatInputView")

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
                        onSend: sendMessage,
                        onDrop: handleDrop,
                        trailingPadding: 8,
                        hasImages: !viewModel.selectedImages.isEmpty
                    )
                }
                .background(.ultraThinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .stroke(
                            isDropTargeted ? Color.blue : Color.gray.opacity(0.2),
                            lineWidth: isDropTargeted ? 2 : 1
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
                        onSend: sendMessage,
                        onDrop: handleDrop,
                        trailingPadding: 56,
                        hasImages: !viewModel.selectedImages.isEmpty
                    )

                    // Buttons container - align bottom
                    HStack(spacing: 6) {
                        Spacer()

                        // Photo menu button
                        ImageMenuButtonView(onSelectImage: selectImage)

                        // Send/Stop button
                        SendButtonView(
                            isProcessing: viewModel.isProcessing,
                            isInputEmpty: viewModel.newMessageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && viewModel.selectedImages.isEmpty,
                            onSend: sendMessage,
                            onStop: stopResponse
                        )
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    // This positions the buttons at the bottom
                    .alignmentGuide(.bottom) { d in d[.bottom] }
                }
                .background(.ultraThinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .stroke(
                            isDropTargeted ? Color.blue : Color.gray.opacity(0.2),
                            lineWidth: isDropTargeted ? 2 : 1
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
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                isFocused = true
            }
        }
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        return FilePickerHelper(viewModel: viewModel).handleDrop(providers: providers)
    }

    private func selectImage() {
        NotificationCenter.default.post(name: NSNotification.Name("SelectPhoto"), object: nil)
    }

    private func sendMessage() {
        viewModel.sendMessage()
    }

    private func stopResponse() {
        viewModel.truncateResponse()
    }
}

#Preview {
    ChatInputView(viewModel: ChatViewModel())
        .environmentObject(AppState())
        .padding()
}
