//
//  FilePickerHelper.swift
//  Tomo
//

import SwiftUI
import UniformTypeIdentifiers

struct FilePickerHelper: View {
    @ObservedObject var viewModel: ChatViewModel

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .onReceive(NotificationCenter.default.publisher(for: .selectPhoto)) { _ in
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
                        Task { @MainActor in
                            viewModel.addImage(image, fileName: url.lastPathComponent)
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
            let suggestedName = provider.suggestedName
            _ = provider.loadObject(ofClass: NSImage.self) { image, _ in
                if let image = image as? NSImage {
                    Task { @MainActor in
                        if let suggestedName = suggestedName {
                            viewModel.addImage(image, fileName: suggestedName)
                        } else {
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
