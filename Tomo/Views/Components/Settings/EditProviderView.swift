import SwiftUI

struct EditProviderView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var providerManager: ProviderConfigurationManager

    let provider: Provider

    @State private var apiKey: String = ""
    @State private var baseURL: String = ""
    @State private var isApiKeyVisible: Bool = false
    @State private var showingError: Bool = false
    @State private var errorMessage: String = ""

    var canSave: Bool {
        !apiKey.isEmpty && (!provider.isCustom || !baseURL.isEmpty)
    }

    var canTestConnection: Bool {
        !apiKey.isEmpty && !baseURL.isEmpty && (provider.selectedModel != nil || !provider.models.isEmpty)
    }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeaderView(title: "Edit Provider", contentPadding: SheetDimensions.contentPadding) {
                dismiss()
            }

            ScrollView {
                VStack(spacing: DesignSystem.Spacing.xl.value) {
                    providerInfoSection

                    if provider.isCustom {
                        baseURLSection
                    }

                    apiKeySection

                    if canTestConnection {
                        testConnectionSection
                    }

                    saveButton
                }
                .padding(.horizontal, SheetDimensions.contentPadding)
                .padding(.vertical, DesignSystem.Spacing.xl.value)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.windowBackgroundColor))
        .alert("Error", isPresented: $showingError) {
            Button("OK") {}
        } message: {
            Text(errorMessage)
        }
        .onAppear {
            loadCurrentValues()
        }
    }

    private var providerInfoSection: some View {
        FormField(label: "Provider Information", systemImage: "server.rack") {
            VStack(spacing: DesignSystem.Spacing.medium.value) {
                HStack {
                    VStack(alignment: .leading, spacing: DesignSystem.Spacing.xs.value) {
                        HStack {
                            Text(provider.name)
                                .font(.headline)

                            if provider.isCustom {
                                Text("Custom")
                                    .font(.caption)
                                    .padding(.horizontal, DesignSystem.Spacing.xs.value)
                                    .padding(.vertical, 2)
                                    .background(.secondary.opacity(0.2))
                                    .clipShape(Capsule())
                            }
                        }

                        Text(provider.baseURL)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }

                    Spacer()
                }
            }
            .padding(DesignSystem.Spacing.base.value)
            .conditionalMaterial(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: DesignSystem.Radius.large.value))
            .overlay(
                RoundedRectangle(cornerRadius: DesignSystem.Radius.large.value)
                    .stroke(Color.gray.opacity(DesignSystem.Opacity.light), lineWidth: DesignSystem.Layout.defaultStrokeWidth)
            )
        }
    }

    private var baseURLSection: some View {
        FormField(label: "Base URL", systemImage: "globe") {
            TextInputField(
                text: $baseURL,
                placeholder: "https://api.example.com/v1",
                onSubmit: {
                    if canSave {
                        saveProvider()
                    }
                },
                trailingContent: {
                    if !baseURL.isEmpty {
                        ClearButton(action: { baseURL = "" })
                    }
                }
            )
        }
    }

    private var apiKeySection: some View {
        VStack(spacing: DesignSystem.Spacing.medium.value) {
            FormField(label: "API Key", systemImage: "key.fill") {
                TextInputField(
                    text: $apiKey,
                    placeholder: "sk-...",
                    isSecure: !isApiKeyVisible,
                    onSubmit: {
                        if canSave {
                            saveProvider()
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

            // API Key URL link for supported providers
            if !provider.isCustom && provider.name != "Ollama",
               let keyUrl = ProviderURLs.apiKeyUrls[provider.baseURL]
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

    private var testConnectionSection: some View {
        ApiConnectionTester(
            apiKey: apiKey,
            baseURL: baseURL,
            model: provider.selectedModel ?? provider.models.first ?? ""
        )
    }

    private var saveButton: some View {
        Button("Save Changes") {
            saveProvider()
        }
        .disabled(!canSave)
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .frame(maxWidth: .infinity)
        .padding(.top, DesignSystem.Spacing.large.value)
    }

    private func loadCurrentValues() {
        apiKey = providerManager.getApiKey(for: provider) ?? ""
        baseURL = provider.baseURL
    }

    private func saveProvider() {
        do {
            var updatedProvider = provider

            if provider.isCustom {
                updatedProvider.baseURL = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
            }

            try providerManager.updateProvider(updatedProvider, apiKey: apiKey)
            dismiss()
        } catch {
            errorMessage = "Failed to update provider: \(error.localizedDescription)"
            showingError = true
        }
    }
}
