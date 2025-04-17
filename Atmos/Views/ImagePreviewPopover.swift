//
//  ImagePreviewPopover.swift
//  Atmos
//
//  Created by AI on 4/30/25.
//

import SwiftUI

struct ImagePreviewPopover: View {
    let image: NSImage

    var body: some View {
        Image(nsImage: image)
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(maxWidth: 800, maxHeight: 600)
            .padding()
    }
}

#Preview {
    ImagePreviewPopover(image: NSImage(systemSymbolName: "photo", accessibilityDescription: nil)!)
}
