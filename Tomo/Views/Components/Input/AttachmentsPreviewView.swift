//
//  AttachmentsPreviewView.swift
//  Tomo
//

import SwiftUI

struct AttachmentsPreviewView: View {
    @ObservedObject var viewModel: ChatViewModel

    var body: some View {
        let elements = viewModel.getCombinedPreviewElements()

        if !elements.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                ScrollViewReader { scrollProxy in
                    HStack(spacing: 0) {
                        // Zero-width scroll target at the true content start:
                        // outside the padding so scrolling to it never hides
                        // the leading inset, and zero-sized so it adds no gap
                        DesignSystem.Colors.clear
                            .frame(width: 0, height: 1)
                            .id("startAnchor")

                        HStack(spacing: DesignSystem.Spacing.medium.rawValue) {
                            ForEach(elements) { element in
                                attachmentCell(for: element)
                                    .transition(.scale(scale: 0.8).combined(with: .opacity))
                            }
                        }
                        .paddingHorizontal(DesignSystem.Spacing.standard)
                    }
                    .paddingVertical(DesignSystem.Spacing.small)
                    // Newest items appear first, so scroll back to the start
                    // whenever one is added
                    .onChange(of: viewModel.selectedImageAttachments.count) { _, _ in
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
            .mask(edgeFadeMask)
            .background(DesignSystem.Colors.background)
            .cornerRadius(DesignSystem.Radius.base)
            .animate(DesignSystem.Duration.standard, value: elements.map(\.id))
        }
    }

    @ViewBuilder
    private func attachmentCell(for element: PreviewElement) -> some View {
        switch element.type {
        case .image:
            if element.index < viewModel.selectedImageAttachments.count {
                let attachment = viewModel.selectedImageAttachments[element.index]
                ImagePreviewCell(
                    image: attachment.image,
                    imageData: attachment.imageData,
                    onRemove: {
                        viewModel.removeImage(id: attachment.id)
                    },
                    sourceApp: attachment.sourceApp,
                    bundleIdentifier: attachment.bundleIdentifier,
                    timestamp: attachment.timestamp
                )
            }
        case .text:
            if element.index < viewModel.selectedTexts.count {
                let capturedText = viewModel.selectedTexts[element.index]
                TextPreviewCell(capturedText: capturedText, onRemove: {
                    viewModel.removeCapturedText(id: capturedText.id)
                })
            }
        }
    }

    /// Fades the strip's edges so off-screen attachments are discoverable
    /// (scroll indicators are hidden)
    private var edgeFadeMask: some View {
        HStack(spacing: 0) {
            LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                .frame(width: DesignSystem.Spacing.standard.rawValue)
            Color.black
            LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: DesignSystem.Spacing.standard.rawValue)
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
