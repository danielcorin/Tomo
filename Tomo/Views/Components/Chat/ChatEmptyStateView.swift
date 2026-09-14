import SwiftUI

struct ChatEmptyStateView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var providerManager: ProviderConfigurationManager
    @EnvironmentObject private var personaManager: PersonaManager
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: DesignSystem.Spacing.large.rawValue) {
            Spacer()

            if providerManager.providers.isEmpty {
                noProviderContent
            } else {
                startConversationContent
            }

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(DesignSystem.Spacing.standard.rawValue)
    }

    @ViewBuilder
    private var noProviderContent: some View {
        Image(systemName: "server.rack")
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(width: 80, height: 80)
            .foregroundColor(DesignSystem.Colors.textSecondary.opacity(DesignSystem.Opacity.medium))

        Text("No Provider Configured")
            .font(DesignSystem.Typography.title2)
            .bold()

        Text("Configure a provider to start chatting")
            .font(DesignSystem.Typography.body)
            .multilineTextAlignment(.center)
            .foregroundColor(DesignSystem.Colors.textSecondary)
            .padding(.horizontal, DesignSystem.Spacing.standard.rawValue)

        Button("Open Provider Settings") {
            NotificationCenter.default.post(
                name: .openSettings,
                object: nil,
                userInfo: ["tab": "Providers"]
            )
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .keyboardShortcut(",", modifiers: .command)
    }

    @ViewBuilder
    private var startConversationContent: some View {
        Image(systemName: "bubble.left.and.bubble.right")
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(width: 80, height: 80)
            .foregroundColor(DesignSystem.Colors.textSecondary.opacity(DesignSystem.Opacity.medium))

        Text("Start a conversation")
            .font(DesignSystem.Typography.title2)
            .bold()

        Text("Type a message to begin chatting")
            .font(DesignSystem.Typography.body)
            .multilineTextAlignment(.center)
            .foregroundColor(DesignSystem.Colors.textSecondary)
            .padding(.horizontal, DesignSystem.Spacing.standard.rawValue)

        VStack(spacing: DesignSystem.Spacing.medium.rawValue) {
            if let selectedProvider = providerManager.selectedProvider {
                ProviderModelCard(
                    provider: selectedProvider,
                    colorScheme: colorScheme,
                    onTap: {
                        appState.toggleModelSelector()
                    }
                )
            }

            PersonaInfoCard(
                persona: personaManager.selectedPersona,
                colorScheme: colorScheme,
                onTap: {
                    appState.showPersonaSelector()
                },
                onClear: personaManager.selectedPersona != nil ? {
                    personaManager.clearSelection()
                } : nil
            )
        }
        .padding(.horizontal, DesignSystem.Spacing.large.rawValue)
    }
}
