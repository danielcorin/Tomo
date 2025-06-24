import SwiftUI

struct PersonaIndicator: View {
    let personaId: UUID?
    @EnvironmentObject private var personaManager: PersonaManager
    @State private var showingPromptPopover = false

    private var persona: Persona? {
        guard let personaId = personaId else { return nil }
        return personaManager.personas.first { $0.id == personaId }
    }

    var body: some View {
        if let persona = persona {
            HStack(spacing: DesignSystem.Spacing.xs.rawValue) {
                Image(systemName: "person.crop.circle.fill")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(DesignSystem.Colors.textSecondary.opacity(0.7))

                Text(persona.name)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundColor(DesignSystem.Colors.textSecondary.opacity(0.8))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                Capsule()
                    .fill(DesignSystem.Colors.textSecondary.opacity(0.1))
            )
            .help(persona.name) // Show full persona name on hover
            .onHover { hovering in
                if hovering {
                    NSCursor.pointingHand.push()
                } else {
                    NSCursor.pop()
                }
            }
            .onTapGesture {
                showingPromptPopover = true
            }
            .popover(isPresented: $showingPromptPopover, arrowEdge: .top) {
                PersonaPromptPopover(persona: persona)
            }
        }
    }
}

struct ActivePersonaIndicator: View {
    let persona: Persona
    @EnvironmentObject private var personaManager: PersonaManager
    @State private var showingPromptPopover = false
    @State private var isHovered = false
    @Environment(\.colorScheme) private var colorScheme
    @State private var disableFrostedGlass = AppConfig.isFrostedGlassDisabled

    var body: some View {
        HStack(spacing: DesignSystem.Spacing.small.rawValue) {
            HStack(spacing: DesignSystem.Spacing.xs.rawValue) {
                Image(systemName: "person.crop.circle.fill")
                    .font(.system(size: DesignSystem.Size.iconSmall, weight: .medium))
                    .foregroundColor(DesignSystem.Colors.textSecondary.opacity(0.8))

                Text(persona.name)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(DesignSystem.Colors.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }

            Spacer()

            Button(action: {
                personaManager.clearSelection()
            }) {
                Image(systemName: "xmark")
                    .font(.system(size: DesignSystem.Size.iconTiny, weight: .medium))
                    .foregroundColor(DesignSystem.Colors.textSecondary.opacity(isHovered ? 1.0 : 0.6))
            }
            .buttonStyle(.plain)
            .contentShape(Circle())
            .help("Clear persona")
        }
        .padding(.horizontal, DesignSystem.Spacing.medium.rawValue)
        .padding(.vertical, DesignSystem.Spacing.xs.rawValue)
        .background(
            RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.rawValue)
                .fill(backgroundMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.rawValue)
                .stroke(DesignSystem.Colors.textSecondary.opacity(0.15), lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onHover { hovering in
            withAnimation(.easeInOut(duration: DesignSystem.Duration.hover.value)) {
                isHovered = hovering
            }
            if hovering {
                NSCursor.pointingHand.push()
            } else {
                NSCursor.pop()
            }
        }
        .onTapGesture {
            showingPromptPopover = true
        }
        .popover(isPresented: $showingPromptPopover, arrowEdge: .top) {
            PersonaPromptPopover(persona: persona)
        }
        .help("Active persona: \(persona.name). Tap to view prompt, or click × to clear.")
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("OpacitySettingsChanged"))) { _ in
            disableFrostedGlass = AppConfig.isFrostedGlassDisabled
        }
    }

    private var backgroundMaterial: AnyShapeStyle {
        if disableFrostedGlass {
            return AnyShapeStyle(colorScheme == .dark ?
                Color.black.opacity(isHovered ? 0.4 : 0.25) :
                Color.white.opacity(isHovered ? 0.9 : 0.7)
            )
        } else {
            return AnyShapeStyle(Material.ultraThinMaterial)
        }
    }
}
