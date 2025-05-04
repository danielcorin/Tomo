//
//  ImagePreviewPopover.swift
//  Atmos
//
//  Created by AI on 8/25/24.
//

import SwiftUI

struct ImagePreviewPopover: View {
    let image: NSImage

    var body: some View {
        VStack {
            Image(nsImage: image)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(maxWidth: 600, maxHeight: 600)
                .padding(DesignSystem.Spacing.large)
        }
        .frame(minWidth: 300, minHeight: 200)
    }
}

#Preview {
    ImagePreviewPopover(image: NSImage(systemSymbolName: "photo", accessibilityDescription: "Test Image") ?? NSImage())
}
