import SwiftUI

struct ModelRow: View {
    let model: String
    let isSelected: Bool
    let onSelect: () -> Void
    let onRemove: (() -> Void)?

    @State private var isHovered = false

    var body: some View {
        HStack {
            HStack {
                SystemImage(
                    isSelected ? "checkmark.circle.fill" : "circle",
                    size: DesignSystem.Size.iconMedium,
                    color: isSelected ? .accentColor : DesignSystem.Colors.textSecondary
                )

                Text(model)
                    .font(.callout)
                    .foregroundColor(isSelected ? .primary : .secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if let onRemove = onRemove {
                Button(action: onRemove) {
                    SystemImage(
                        "trash",
                        size: DesignSystem.Size.iconSmall,
                        color: isHovered ? DesignSystem.Colors.destructive : DesignSystem.Colors.textSecondary
                    )
                }
                .buttonStyle(.plain)
                .frame(width: DesignSystem.Size.iconLarge, height: DesignSystem.Size.iconLarge)
                .contentShape(Circle())
                .withHoverEffectAndCursor($isHovered)
            }
        }
        .padding(.horizontal, DesignSystem.Spacing.base.value)
        .padding(.vertical, DesignSystem.Spacing.small.value)
        .background(
            RoundedRectangle(cornerRadius: DesignSystem.Radius.base.value)
                .fill(isSelected ? Color.accentColor.opacity(0.3) : Color.clear)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            onSelect()
        }
        .contextMenu {
            if !isSelected {
                Button("Select Model") {
                    onSelect()
                }
            }

            Button("Copy Model Name") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(model, forType: .string)
            }

            if let onRemove = onRemove {
                Button("Delete Model", role: .destructive) {
                    onRemove()
                }
            }
        }
    }
}
