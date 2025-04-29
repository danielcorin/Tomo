import SwiftUI

struct SheetHeaderView: View {
    let title: String
    let contentPadding: CGFloat
    let onClose: () -> Void

    var body: some View {
        HStack {
            Text(title)
                .font(.headline)
                .fontWeight(.bold)

            Spacer()

            Button(action: onClose) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
                    .font(.system(size: 16))
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.escape, modifiers: [])
            .modifier(HoverEffectModifier())
        }
        .padding(.horizontal, contentPadding)
        .padding(.vertical, 12)
    }
}
