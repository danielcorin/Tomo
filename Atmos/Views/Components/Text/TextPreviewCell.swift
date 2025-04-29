import SwiftUI

struct TextPreviewCell: View {
    let capturedText: CapturedText
    let onRemove: () -> Void
    @State private var showPreview = false

    var body: some View {
        ZStack(alignment: .top) {
            // Background and border
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(.textBackgroundColor).opacity(0.2))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.gray.opacity(0.2), lineWidth: 1)
                )
                .frame(width: 80, height: 80)

            // Content with fixed header
            VStack(alignment: .leading, spacing: 0) {
                // Fixed header area with app name and close button
                HStack {
                    // App info
                    HStack(spacing: 2) {
                        Image(systemName: "doc.text")
                            .font(.system(size: 8))

                        Text(capturedText.sourceApp)
                            .font(.system(size: 8))
                            .fontWeight(.medium)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .foregroundColor(.secondary)
                    }

                    Spacer()

                    // Remove button
                    Button(action: onRemove) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 10))
                            .foregroundColor(.white)
                            .background(Color.black.opacity(0.6))
                            .clipShape(Circle())
                    }
                    .buttonStyle(BorderlessButtonStyle())
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 0)
                .frame(height: 16)
                .background(Color(.textBackgroundColor).opacity(0.4))
                .zIndex(1) // Ensure header stays on top

                // Divider
                Divider()
                    .padding(.horizontal, 2)

                // Scrollable text area
                ScrollView(.vertical, showsIndicators: false) {
                    Text(capturedText.text)
                        .font(.system(size: 9))
                        .lineLimit(nil) // Allow unlimited lines within the scroll view
                        .padding(.horizontal, 4)
                        .padding(.vertical, 4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 60) // Increase scroll area height
            }
            .frame(width: 80, height: 80)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .onTapGesture {
                showPreview = true
            }
            .popover(isPresented: $showPreview, arrowEdge: .bottom) {
                TextPreviewPopover(capturedText: capturedText)
            }
        }
        .frame(width: 80, height: 80)
    }
}
