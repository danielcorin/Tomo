import SwiftUI

struct ImageThumbnail: View {
    let image: NSImage
    @State private var showPreview = false

    var body: some View {
        Image(nsImage: image)
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(height: 150)
            .cornerRadius(DesignSystem.Radius.medium)
            .overlay(
                RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.rawValue)
                    .stroke(DesignSystem.Colors.border, lineWidth: DesignSystem.Layout.defaultStrokeWidth)
            )
            .onTapGesture {
                showPreview = true
            }
            .popover(isPresented: $showPreview, arrowEdge: .bottom) {
                ImagePreviewPopover(image: image)
            }
    }
}
