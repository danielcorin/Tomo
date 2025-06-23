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
