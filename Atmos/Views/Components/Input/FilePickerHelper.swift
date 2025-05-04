//
//  FilePickerHelper.swift
//  Atmos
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
        let found = providers.first { provider in
            provider.canLoadObject(ofClass: NSImage.self)
        }

        if let provider = found {
            _ = provider.loadObject(ofClass: NSImage.self) { image, error in
                if let image = image as? NSImage {
                    Task { @MainActor in
                        withAnimation(.easeInOut(duration: DesignSystem.Duration.standard.rawValue)) {
                            viewModel.addImage(image)
                        }
                    }
                }
            }
            return true
        }
        return false
    }
}

#Preview {
    FilePickerHelper(viewModel: ChatViewModel())
}
