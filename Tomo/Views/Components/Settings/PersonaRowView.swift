import SwiftUI

struct PersonaRowView: View {
    let persona: Persona
    let isSelected: Bool
    let onSelect: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    @State private var isMenuButtonHovered = false
    @State private var isRowHovered = false

    private var backgroundFill: Color {
        if isSelected {
            return Color.accentColor.opacity(0.1)
        } else if isRowHovered {
            return DesignSystem.Colors.background
        } else {
            return Color.clear
        }
    }

    private var borderColor: Color {
        return isSelected ? Color.accentColor.opacity(0.3) : Color.clear
    }

    var body: some View {
        HStack(spacing: DesignSystem.Spacing.medium.value) {
            HStack(spacing: DesignSystem.Spacing.small.value) {
                SystemImage(
                    isSelected ? "checkmark.circle.fill" : "circle",
                    size: DesignSystem.Size.iconMedium,
                    color: isSelected ? .accentColor : DesignSystem.Colors.textSecondary
                )

                Text(persona.name)
                    .font(.body)
                    .fontWeight(isSelected ? .semibold : .regular)
                    .foregroundColor(isSelected ? .primary : .secondary)
            }

            Spacer()

            Menu {
                if !isSelected {
                    Button("Select") {
                        onSelect()
                    }
                }

                Button("Edit") {
                    onEdit()
                }

                Button("Delete", role: .destructive) {
                    onDelete()
                }
            } label: {
                SystemImage(
                    "ellipsis.circle",
                    size: DesignSystem.Size.iconMedium,
                    color: isMenuButtonHovered ? DesignSystem.Colors.textPrimary : DesignSystem.Colors.textSecondary
                )
            }
            .buttonStyle(.plain)
            .withHoverEffectAndCursor($isMenuButtonHovered)
        }
        .padding(DesignSystem.Spacing.medium.value)
        .background(
            RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.value)
                .fill(backgroundFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.value)
                .stroke(borderColor, lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            onSelect()
        }
        .onHover { hovering in
            isRowHovered = hovering
        }
        .contextMenu {
            if !isSelected {
                Button("Select") {
                    onSelect()
                }
            }

            Button("Edit") {
                onEdit()
            }

            Button("Delete", role: .destructive) {
                onDelete()
            }
        }
    }
}
