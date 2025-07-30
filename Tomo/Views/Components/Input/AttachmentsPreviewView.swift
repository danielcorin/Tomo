//
//  AttachmentsPreviewView.swift
//  Tomo
//
//  Created by AI on 4/15/25.
//

import SwiftUI

struct AttachmentsPreviewView: View {
    @ObservedObject var viewModel: ChatViewModel

    // Create a computed property that only depends on attachment data
    private var hasAttachments: Bool {
        !viewModel.selectedImages.isEmpty || !viewModel.selectedTexts.isEmpty
    }

    var body: some View {
        if !viewModel.selectedImages.isEmpty || !viewModel.selectedTexts.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                ScrollViewReader { scrollProxy in
                    HStack(spacing: DesignSystem.Spacing.medium.rawValue) {
                        // Create a combined array of elements to display
                        let combinedElements = viewModel.getCombinedPreviewElements()

                        // Display in reverse order to show newest items on the left
                        // Add an anchor at the beginning since newest items appear first in the HStack
                        DesignSystem.Colors.clear
                            .frame(width: 1, height: 1)
                            .id("startAnchor")

                        ForEach(combinedElements) { element in
                            switch element.type {
                            case .image:
                                if let imageIndex = element.index, imageIndex < viewModel.selectedImages.count {
                                    ImagePreviewCell(
                                        image: viewModel.selectedImages[imageIndex],
                                        onRemove: {
                                            viewModel.removeImage(at: imageIndex)
                                        },
                                        sourceApp: imageIndex < viewModel.selectedSourceApps.count ? viewModel.selectedSourceApps[imageIndex] : nil,
                                        bundleIdentifier: imageIndex < viewModel.selectedBundleIdentifiers.count ? viewModel.selectedBundleIdentifiers[imageIndex] : nil,
                                        timestamp: imageIndex < viewModel.selectedImageTimestamps.count ? viewModel.selectedImageTimestamps[imageIndex] : nil
                                    )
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
                    .paddingHorizontal(DesignSystem.Spacing.medium)
                    .paddingVertical(DesignSystem.Spacing.small)
                    .onChange(of: viewModel.selectedImages.count) { _, _ in
                        scrollToStart(scrollProxy)
                    }
                    .onChange(of: viewModel.selectedTexts.count) { _, _ in
                        scrollToStart(scrollProxy)
                    }
                    .onAppear {
                        scrollToStart(scrollProxy)
                    }
                }
            }
            .frame(height: 100)
            .background(DesignSystem.Colors.background)
            .cornerRadius(DesignSystem.Radius.base)
            .animate(DesignSystem.Duration.standard, value: viewModel.selectedImages.count)
            .animate(DesignSystem.Duration.standard, value: viewModel.selectedTexts.count)
        }
    }

    private func scrollToStart(_ scrollProxy: ScrollViewProxy) {
        withAnimation(.easeInOut(duration: DesignSystem.Duration.standard.rawValue)) {
            scrollProxy.scrollTo("startAnchor", anchor: .leading)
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
