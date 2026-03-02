import SwiftUI

struct PersonaInfoCard: View {
    let persona: Persona?
    let colorScheme: ColorScheme
    let onTap: () -> Void
    let onClear: (() -> Void)?

    @State private var isHovered = false
    @State private var isClearButtonHovered = false
    @State private var disableFrostedGlass = AppConfig.isFrostedGlassDisabled

    var body: some View {
        HStack {
            Text("Persona:")
                .foregroundColor(DesignSystem.Colors.textSecondary)
                .frame(width: 60, alignment: .leading)
            Text(persona?.name ?? "None")
                .fontWeight(.medium)
                .foregroundColor(DesignSystem.Colors.textPrimary)
            Spacer()

            if let onClear = onClear, persona != nil {
                Button(action: onClear) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: DesignSystem.Size.iconMedium))
                        .foregroundColor(isClearButtonHovered ? DesignSystem.Colors.textPrimary : DesignSystem.Colors.textSecondary)
                }
                .buttonStyle(.plain)
                .contentShape(Rectangle())
                .onHover { hovering in
                    withAnimation(.easeInOut(duration: 0.15)) {
                        isClearButtonHovered = hovering
                    }
                    if hovering {
                        NSCursor.pointingHand.push()
                    } else {
                        NSCursor.pop()
                    }
                }
                .help("Clear persona")
            }
        }
        .font(DesignSystem.Typography.body)
        .padding(DesignSystem.Spacing.standard.rawValue)
        .background(
            RoundedRectangle(cornerRadius: DesignSystem.Radius.large.rawValue)
                .fill(backgroundMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DesignSystem.Radius.large.rawValue)
                .stroke(DesignSystem.Colors.textSecondary.opacity(isHovered ? 0.4 : 0.2), lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.2)) {
                isHovered = hovering
            }
            if hovering {
                NSCursor.pointingHand.push()
            } else {
                NSCursor.pop()
            }
        }
        .onTapGesture {
            onTap()
        }
        .onReceive(NotificationCenter.default.publisher(for: .opacitySettingsChanged)) { _ in
            disableFrostedGlass = AppConfig.isFrostedGlassDisabled
        }
    }

    private var backgroundMaterial: AnyShapeStyle {
        if disableFrostedGlass {
            return AnyShapeStyle(colorScheme == .dark ?
                Color.black.opacity(isHovered ? 0.4 : 0.3) :
                Color.white.opacity(isHovered ? 0.9 : 0.8)
            )
        } else {
            return AnyShapeStyle(Material.ultraThinMaterial)
        }
    }
}
