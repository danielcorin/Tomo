import SwiftUI

struct ImagePreviewCell: View {
    let image: NSImage
    let onRemove: () -> Void
    @State private var showPreview = false

    var body: some View {
        ZStack(alignment: .topTrailing) {
            // Image preview
            Image(nsImage: image)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 80, height: 80)
                .cornerRadius(8)
                .clipped()
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.gray.opacity(0.2), lineWidth: 1)
                )
                .onTapGesture {
                    showPreview = true
                }
                .popover(isPresented: $showPreview, arrowEdge: .bottom) {
                    ImagePreviewPopover(image: image)
                }

            // Remove button
            Button(action: onRemove) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 10))
                    .foregroundColor(.white)
                    .background(Color.black.opacity(0.6))
                    .clipShape(Circle())
            }
            .buttonStyle(BorderlessButtonStyle())
            .padding(4)
        }
    }
}
