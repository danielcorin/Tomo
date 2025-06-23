import SwiftUI

struct SelectorTabControl: View {
    @Binding var selectorMode: SelectorMode
    let onModeChanged: (SelectorMode, SelectorMode) -> Void

    var body: some View {
        HStack(spacing: DesignSystem.Spacing.xs.value) {
            ForEach(SelectorMode.allCases, id: \.self) { mode in
                SelectorTabButton(
                    title: mode.rawValue,
                    isSelected: selectorMode == mode,
                    action: {
                        if mode != selectorMode {
                            let oldMode = selectorMode
                            onModeChanged(oldMode, mode)
                        }
                    }
                )
            }
        }
        .padding(.horizontal, DesignSystem.Spacing.medium.value)
        .padding(.vertical, DesignSystem.Spacing.small.value)
    }
}

struct SelectorTabButton: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(DesignSystem.Typography.body.value)
                .fontWeight(isSelected ? .semibold : .medium)
                .foregroundColor(textColor)
                .padding(.horizontal, DesignSystem.Spacing.medium.value)
                .padding(.vertical, DesignSystem.Spacing.small.value)
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.value)
                        .fill(backgroundFill)
                        .animation(.easeInOut(duration: DesignSystem.Duration.standard.value), value: isSelected)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.value)
                        .stroke(borderColor, lineWidth: DesignSystem.Layout.highlightedStrokeWidth)
                        .animation(.easeInOut(duration: DesignSystem.Duration.standard.value), value: isSelected)
                )
        }
        .buttonStyle(.plain)
        .contentShape(Rectangle())
        .onHover { hovering in
            withAnimation(.easeInOut(duration: DesignSystem.Duration.hover.value)) {
                isHovered = hovering
            }
        }
    }

    private var textColor: Color {
        if isSelected {
            return .accentColor
        } else if isHovered {
            return DesignSystem.Colors.textPrimary
        } else {
            return DesignSystem.Colors.textSecondary
        }
    }

    private var backgroundFill: Color {
        if isSelected {
            return Color.accentColor.opacity(DesignSystem.Opacity.ultraLight)
        } else if isHovered {
            return DesignSystem.Colors.background.opacity(DesignSystem.Opacity.high)
        } else {
            return Color.clear
        }
    }

    private var borderColor: Color {
        if isSelected {
            return Color.accentColor.opacity(DesignSystem.Opacity.medium)
        } else if isHovered {
            return DesignSystem.Colors.border.opacity(DesignSystem.Opacity.medium)
        } else {
            return Color.clear
        }
    }
}

#Preview {
    SelectorTabControl(
        selectorMode: .constant(.models),
        onModeChanged: { _, _ in }
    )
}
