import SwiftUI

struct ModelRemoveRow: View {
    let model: String
    let isHovered: Bool
    let onRemove: () -> Void
    let onHoverChange: (Bool) -> Void

    @State private var isButtonHovered = false

    var body: some View {
        HStack {
            Text(model)
                .font(DesignSystem.Typography.body.value)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button(action: onRemove) {
                SystemImage(
                    "minus.circle.fill",
                    size: DesignSystem.Size.iconMedium,
                    color: isHovered ? DesignSystem.Colors.destructive : DesignSystem.Colors.error
                )
            }
            .buttonStyle(.plain)
            .withHoverEffectAndCursor($isButtonHovered)
            .onChange(of: isButtonHovered) { _, newValue in
                onHoverChange(newValue)
            }
        }
        .padding(.horizontal, DesignSystem.Spacing.medium.value)
        .padding(.vertical, DesignSystem.Spacing.small.value)
        .conditionalMaterial(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.value))
    }
}
