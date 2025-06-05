import SwiftUI

struct SheetHeaderView: View {
    let title: String
    let contentPadding: CGFloat
    let onClose: () -> Void

    @State private var isHovered = false

    var body: some View {
        HStack {
            Text(title)
                .font(DesignSystem.Typography.headline)
                .fontWeight(.bold)

            Spacer()

            Button(action: onClose) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(isHovered ? DesignSystem.Colors.textPrimary : DesignSystem.Colors.textSecondary)
                    .font(.system(size: DesignSystem.Size.iconMedium))
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.escape, modifiers: [])
            .withHoverEffectAndCursor($isHovered)
        }
        .padding(.horizontal, contentPadding)
        .paddingVertical(DesignSystem.Spacing.standard)
    }
}
