import SwiftUI

struct PersonaPromptPopover: View {
    let persona: Persona?

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.medium.value) {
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
                        NotificationCenter.default.post(
                            name: .openSettings,
                            object: nil,
                            userInfo: ["tab": "Personas"]
                        )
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

                VStack(alignment: .leading, spacing: DesignSystem.Spacing.small.value) {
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
        .padding(DesignSystem.Spacing.base.value)
        .frame(width: 300)
    }
}
