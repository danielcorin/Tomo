import SwiftUI

struct ProviderTypePicker: View {
    @Binding var selectedProviderType: String
    let preConfiguredTypes: [String]
    let providerManager: ProviderConfigurationManager

    var body: some View {
        Picker("Provider Type", selection: $selectedProviderType) {
            Text("Select Provider").tag("")

            ForEach(preConfiguredTypes, id: \.self) { providerType in
                Text(providerManager.isProviderTypeConfigured(providerType)
                    ? "\(providerType) (Already configured)"
                    : providerType)
                    .tag(providerType)
            }

            Text("Custom").tag("Custom")
        }
        .pickerStyle(.menu)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DesignSystem.Spacing.base.value)
        .conditionalMaterial(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: DesignSystem.Radius.large.value))
        .overlay(
            RoundedRectangle(cornerRadius: DesignSystem.Radius.large.value)
                .stroke(Color.gray.opacity(DesignSystem.Opacity.light), lineWidth: DesignSystem.Layout.defaultStrokeWidth)
        )
    }
}

struct DuplicateProviderInfoPanel: View {
    @Binding var suggestedProviderName: String
    let selectedProviderType: String
    let canSave: Bool
    let onSave: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.medium.value) {
            HStack(spacing: DesignSystem.Spacing.small.value) {
                SystemImage(
                    "info.circle.fill",
                    size: DesignSystem.Size.iconMedium,
                    color: DesignSystem.Colors.info
                )
                Text("This provider type is already configured. You can add another instance with a unique name.")
                    .font(DesignSystem.Typography.caption.value)
                    .foregroundColor(DesignSystem.Colors.textSecondary)
                    .multilineTextAlignment(.leading)
            }

            FormField(label: "Provider Name", systemImage: "tag") {
                TextInputField(
                    text: $suggestedProviderName,
                    placeholder: suggestedProviderName.isEmpty ? selectedProviderType : suggestedProviderName,
                    onSubmit: {
                        if canSave {
                            onSave()
                        }
                    },
                    trailingContent: {
                        if !suggestedProviderName.isEmpty {
                            ClearButton(action: { suggestedProviderName = "" })
                        }
                    }
                )
            }
        }
        .padding(DesignSystem.Spacing.large.value)
        .background(
            DesignSystem.Colors.info.opacity(DesignSystem.Opacity.ultraLight),
            in: RoundedRectangle(cornerRadius: DesignSystem.Radius.large.value)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DesignSystem.Radius.large.value)
                .stroke(DesignSystem.Colors.info.opacity(DesignSystem.Opacity.light), lineWidth: DesignSystem.Layout.defaultStrokeWidth)
        )
    }
}

struct ApiKeyFormSection: View {
    @Binding var apiKey: String
    @Binding var isApiKeyVisible: Bool
    let selectedProviderType: String
    let isCustomProvider: Bool
    let canSave: Bool
    let onSave: () -> Void

    var body: some View {
        VStack(spacing: DesignSystem.Spacing.medium.value) {
            FormField(label: "API Key", systemImage: "key.fill") {
                TextInputField(
                    text: $apiKey,
                    placeholder: "sk-...",
                    isSecure: !isApiKeyVisible,
                    onSubmit: {
                        if canSave {
                            onSave()
                        }
                    },
                    trailingContent: {
                        HStack(spacing: DesignSystem.Spacing.xs.value) {
                            if !apiKey.isEmpty {
                                ClearButton(action: { apiKey = "" })
                            }

                            ToggleVisibilityButton(isVisible: $isApiKeyVisible)
                        }
                    }
                )
            }

            if !selectedProviderType.isEmpty && !isCustomProvider && selectedProviderType != "Ollama",
               let preConfigured = Provider.preConfiguredProviders.first(where: { $0.name == selectedProviderType }),
               let keyUrl = ProviderURLs.apiKeyUrls[preConfigured.baseURL]
            {
                HStack(spacing: DesignSystem.Spacing.small.value) {
                    SystemImage(
                        "link",
                        size: DesignSystem.Size.iconSmall,
                        color: DesignSystem.Colors.accent
                    )

                    Button("Get API Key") {
                        if let url = URL(string: keyUrl) {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .buttonStyle(.plain)
                    .foregroundColor(DesignSystem.Colors.accent)
                    .font(DesignSystem.Typography.caption.value)

                    Spacer()
                }
                .padding(.top, DesignSystem.Spacing.xs.value)
            }
        }
    }
}

struct CustomProviderFieldsSection: View {
    @Binding var customName: String
    @Binding var customBaseURL: String
    let canSave: Bool
    let onSave: () -> Void

    var body: some View {
        VStack(spacing: DesignSystem.Spacing.large.value) {
            FormField(label: "Provider Name", systemImage: "tag") {
                TextInputField(
                    text: $customName,
                    placeholder: "My Custom Provider",
                    onSubmit: {
                        if canSave {
                            onSave()
                        }
                    },
                    trailingContent: {
                        if !customName.isEmpty {
                            ClearButton(action: { customName = "" })
                        }
                    }
                )
            }

            FormField(label: "Base URL", systemImage: "globe") {
                TextInputField(
                    text: $customBaseURL,
                    placeholder: "https://api.example.com/v1",
                    onSubmit: {
                        if canSave {
                            onSave()
                        }
                    },
                    trailingContent: {
                        if !customBaseURL.isEmpty {
                            ClearButton(action: { customBaseURL = "" })
                        }
                    }
                )
            }
        }
    }
}
