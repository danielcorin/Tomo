import SwiftUI

struct SelectedPersonaCard: View {
    let persona: Persona
    @EnvironmentObject private var personaManager: PersonaManager

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.medium.value) {
            HStack {
                Text(persona.name)
                    .font(.headline)
                    .foregroundColor(.primary)

                Spacer()

                HStack(spacing: DesignSystem.Spacing.xs.value) {
                    Text("Active")
                        .font(.caption)
                        .fontWeight(.medium)

                    Button(action: {
                        personaManager.clearSelection()
                    }) {
                        SystemImage("xmark", size: 10, color: .primary)
                            .opacity(0.8)
                    }
                    .buttonStyle(.plain)
                    .help("Clear this persona")
                    .contentShape(Circle())
                }
                .padding(.horizontal, DesignSystem.Spacing.xs.value)
                .padding(.vertical, 4)
                .frame(height: 20)
                .background(.green.opacity(0.6))
                .foregroundColor(.primary)
                .clipShape(Capsule())
            }

            if !persona.prompt.isEmpty {
                VStack(alignment: .leading, spacing: DesignSystem.Spacing.xs.value) {
                    Text("System Prompt:")
                        .font(.caption)
                        .fontWeight(.medium)
                        .foregroundColor(.secondary)

                    ScrollView {
                        Text(persona.prompt)
                            .font(.body)
                            .foregroundColor(.primary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: .infinity)
                }
            } else {
                Text("No system prompt set")
                    .font(.body)
                    .foregroundColor(.secondary)
                    .italic()
                    .frame(maxHeight: .infinity, alignment: .top)
            }
        }
        .padding(DesignSystem.Spacing.medium.value)
        .background(.quaternary.opacity(0.5))
        .clipShape(RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.value))
        .overlay(
            RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.value)
                .stroke(.quaternary, lineWidth: 1)
        )
    }
}
