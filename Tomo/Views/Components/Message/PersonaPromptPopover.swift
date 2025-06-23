import SwiftUI

struct PersonaPromptPopover: View {
    let persona: Persona?
    @Environment(\.openSettings) private var openSettings
    @EnvironmentObject private var appState: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.medium.rawValue) {
            if let persona = persona {
                                HStack {
                    Image(systemName: "person.crop.circle.fill")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(DesignSystem.Colors.textSecondary)

                    Text(persona.name)
                        .font(DesignSystem.Typography.headline)
                        .fontWeight(.semibold)

                    Spacer()

                    Button(action: {
                        appState.openSettingsTab("Personas")
                        openSettings()
                    }) {
                        Image(systemName: "gearshape.fill")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(DesignSystem.Colors.textSecondary)
                    }
                    .buttonStyle(.plain)
                    .onHover { hovering in
                        if hovering {
                            NSCursor.pointingHand.push()
                        } else {
                            NSCursor.pop()
                        }
                    }
                    .help("Edit Persona")
                }

                Divider()

                VStack(alignment: .leading, spacing: DesignSystem.Spacing.small.rawValue) {
                    Text("System Prompt")
                        .font(DesignSystem.Typography.caption)
                        .foregroundColor(DesignSystem.Colors.textSecondary)
                        .textCase(.uppercase)
                        .tracking(0.5)

                    ScrollView {
                        Text(persona.prompt.isEmpty ? "No system prompt configured" : persona.prompt)
                            .font(DesignSystem.Typography.body)
                            .foregroundColor(persona.prompt.isEmpty ? DesignSystem.Colors.textSecondary : DesignSystem.Colors.textPrimary)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 200)
                }
            }
        }
        .padding(DesignSystem.Spacing.base.rawValue)
        .frame(width: 300)
    }
}
