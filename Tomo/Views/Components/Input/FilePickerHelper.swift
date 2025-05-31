//
//  FilePickerHelper.swift
//  Tomo
//
//  Created by AI on 4/15/25.
//

import SwiftUI
import UniformTypeIdentifiers

struct FilePickerHelper: View {
    @ObservedObject var viewModel: ChatViewModel

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("SelectPhoto"))) { _ in
                selectImage()
            }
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
                        // Use Task to move work to a background thread if needed
                        Task { @MainActor in
                            withAnimation(.easeInOut(duration: DesignSystem.Duration.standard.rawValue)) {
                                viewModel.addImage(image)
                            }
                        }
                    }
                }
            }
        }
    }

    func handleDrop(providers: [NSItemProvider]) -> Bool {
        var foundImages = false

        // Filter providers that can load NSImage objects
        let imageProviders = providers.filter { provider in
            provider.canLoadObject(ofClass: NSImage.self)
        }

        // If no image providers found, return false
        guard !imageProviders.isEmpty else {
            return false
        }

        // Process each image provider
        for provider in imageProviders {
            _ = provider.loadObject(ofClass: NSImage.self) { image, error in
                if let image = image as? NSImage {
                    Task { @MainActor in
                        withAnimation(.easeInOut(duration: DesignSystem.Duration.standard.rawValue)) {
                            viewModel.addImage(image)
                        }
                    }
                }
            }
            foundImages = true
        }

        return foundImages
    }
}

#Preview {
    FilePickerHelper(viewModel: ChatViewModel())
}
