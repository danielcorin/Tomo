//
//  SafeImageView.swift
//  Atmos
//
//  Created by AI on 4/17/25.
//

import SwiftUI

struct SafeImageView: View {
    let image: NSImage
    
    var body: some View {
        // Use GeometryReader to better handle image sizing
        GeometryReader { geometry in
            Image(nsImage: image)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: geometry.size.width, height: geometry.size.height)
                .onAppear {
                    // Ensure image is properly loaded on appear
                    let _ = image.size
                }
        }
    }
}

#Preview {
    SafeImageView(image: NSImage(systemSymbolName: "photo", accessibilityDescription: nil)!)
        .frame(width: 300, height: 200)
}
