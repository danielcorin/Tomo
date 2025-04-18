//
//  ChatInputView.swift
//  Atmos
//
//  Created by AI on 4/15/25.
//

import SwiftUI
import UniformTypeIdentifiers

struct ChatInputView: View {
    @ObservedObject var viewModel: ChatViewModel
    @FocusState private var isFocused: Bool
    @Environment(\.colorScheme) private var colorScheme
    @State private var isDropTargeted = false

    var body: some View {
        VStack(spacing: 10) {
            // Image preview area
            if !viewModel.selectedImages.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(Array(viewModel.selectedImages.enumerated()), id: \.element) { index, image in
                            ImagePreviewCell(
                                image: image,
                                onRemove: {
                                    viewModel.removeImage(at: index)
                                },
                                onImageEdit: { original, edited in
                                    viewModel.updateEditedImage(original: original, edited: edited)
                                }
                            )
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                }
                .frame(height: 100)
                .background(Color.gray.opacity(0.1))
                .cornerRadius(12)
            }

            HStack(alignment: .lastTextBaseline, spacing: 8) {
                TextEditor(text: $viewModel.newMessageText)
                    .font(.body)
                    .frame(minHeight: 16, maxHeight: 100)
                    .textFieldStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .padding(.vertical, 6)
                    .padding(.horizontal, 10)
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

                // Attachment button
                if !viewModel.isProcessing {
                    Button(action: selectImage) {
                        Image(systemName: "photo")
                            .foregroundColor(colorScheme == .dark ? Color.white : Color.black)
                            .font(.title2)
                            .padding(6)
                            .background(
                                Circle()
                                    .fill(Color.white.opacity(0.3))
                                    .shadow(color: Color.black.opacity(0.1), radius: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }

                if viewModel.isProcessing {
                    Button(action: stopResponse) {
                        Image(systemName: "stop.circle.fill")
                            .foregroundColor(Color.red)
                            .font(.title2)
                            .padding(6)
                            .background(
                                Circle()
                                    .fill(Color.white.opacity(0.3))
                                    .shadow(color: Color.black.opacity(0.1), radius: 1)
                            )
                    }
                    .buttonStyle(.plain)
                } else {
                    Button(action: sendMessage) {
                        Image(systemName: "arrow.up.circle.fill")
                            .foregroundColor(colorScheme == .dark ? Color.white : Color.black)
                            .font(.title2)
                            .padding(6)
                            .background(
                                Circle()
                                    .fill(Color.white.opacity(0.3))
                                    .shadow(color: Color.black.opacity(0.1), radius: 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(viewModel.newMessageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && viewModel.selectedImages.isEmpty)
                }
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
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
    let onImageEdit: (NSImage, NSImage) -> Void
    
    @State private var showPreview = false
    @State private var showEditor = false
    @State private var editedImage: NSImage? = nil

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Image(nsImage: editedImage ?? image)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 80, height: 80)
                .cornerRadius(8)
                .clipped()
                .onTapGesture {
                    showEditor = true
                }
                .sheet(isPresented: $showEditor) {
                    ImageEditorView(originalImage: image, editedImage: $editedImage)
                        .onDisappear {
                            if let edited = editedImage {
                                onImageEdit(image, edited)
                            }
                        }
                }
                .contextMenu {
                    Button("Preview") {
                        showPreview = true
                    }
                    
                    Button("Edit") {
                        showEditor = true
                    }
                }
                .popover(isPresented: $showPreview, arrowEdge: .bottom) {
                    ImagePreviewPopover(image: editedImage ?? image)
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
    struct ImagePreviewCellPreview: View {
        @State private var image = NSImage(systemSymbolName: "photo", accessibilityDescription: nil)!
        
        var body: some View {
            ImagePreviewCell(
                image: image,
                onRemove: {},
                onImageEdit: { _, _ in }
            )
        }
    }
    
    return VStack {
        ChatInputView(viewModel: ChatViewModel())
            .padding()
        
        ImagePreviewCellPreview()
            .frame(width: 100, height: 100)
            .padding()
    }
}
