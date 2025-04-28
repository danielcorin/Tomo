import SwiftUI

struct ImageThumbnail: View {
    let image: NSImage
    @State private var showPreview = false

    var body: some View {
        Image(nsImage: image)
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(height: 150)
            .cornerRadius(8)
            .onTapGesture {
                showPreview = true
            }
            .popover(isPresented: $showPreview, arrowEdge: .bottom) {
                ImagePreviewPopover(image: image)
            }
    }
}
