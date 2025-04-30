//
//  AttachmentsPreviewView.swift
//  Atmos
//
//  Created by AI on 4/15/25.
//

import SwiftUI

struct AttachmentsPreviewView: View {
    @ObservedObject var viewModel: ChatViewModel

    var body: some View {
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
    }
}

#Preview {
    struct PreviewWrapper: View {
        @StateObject private var viewModel = ChatViewModel()

        var body: some View {
            VStack {
                AttachmentsPreviewView(viewModel: viewModel)
                Button("Add Dummy Image") {
                    if let image = NSImage(systemSymbolName: "photo", accessibilityDescription: nil) {
                        viewModel.addImage(image)
                    }
                }
            }
            .frame(height: 200)
            .padding()
        }
    }

    return PreviewWrapper()
}
