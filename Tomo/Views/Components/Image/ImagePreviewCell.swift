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
                .cornerRadius(DesignSystem.Radius.medium)
                .clipped()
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

            // Remove button
            Button(action: onRemove) {
                SystemImage("xmark.circle.fill", size: DesignSystem.Size.iconSmall, color: DesignSystem.Colors.textPrimary)
                    .background(DesignSystem.Colors.textTertiary.opacity(DesignSystem.Opacity.high))
                    .clipShape(Circle())
            }
            .buttonStyle(BorderlessButtonStyle())
            .padding(DesignSystem.Spacing.xs)
        }
    }
}
