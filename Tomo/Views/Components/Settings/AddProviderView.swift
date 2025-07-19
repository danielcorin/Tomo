import SwiftUI

struct AddProviderView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var providerManager: ProviderConfigurationManager

    @State private var selectedProviderType: String = ""
    @State private var customName: String = ""
    @State private var customBaseURL: String = ""
    @State private var apiKey: String = ""
    @State private var isApiKeyVisible: Bool = false
    @State private var models: [String] = []
    @State private var newModel: String = ""
    @State private var showingError: Bool = false
    @State private var errorMessage: String = ""
    @State private var suggestedProviderName: String = ""
    @State private var hoveredModelButtons: Set<String> = []

    private let preConfiguredTypes = Provider.preConfiguredProviders.map { $0.name }

    var isCustomProvider: Bool {
        selectedProviderType == "Custom"
    }

    var canSave: Bool {
        if isCustomProvider {
            return !customName.isEmpty && !customBaseURL.isEmpty && !apiKey.isEmpty && !models.isEmpty
        } else {
            let hasValidName = !providerManager.isProviderTypeConfigured(selectedProviderType) || !suggestedProviderName.isEmpty
            return !selectedProviderType.isEmpty && !apiKey.isEmpty && hasValidName
        }
    }

    var canTestConnection: Bool {
        if isCustomProvider {
            return !apiKey.isEmpty && !customBaseURL.isEmpty && !models.isEmpty
        } else {
            return !selectedProviderType.isEmpty && !apiKey.isEmpty
        }
    }

    var currentBaseURL: String {
        if isCustomProvider {
            return customBaseURL
        } else if let preConfigured = Provider.preConfiguredProviders.first(where: { $0.name == selectedProviderType }) {
            return preConfigured.baseURL
        }
        return ""
    }

    var currentModel: String {
        if isCustomProvider {
            return models.first ?? ""
        } else if let preConfigured = Provider.preConfiguredProviders.first(where: { $0.name == selectedProviderType }) {
            return preConfigured.selectedModel ?? preConfigured.models.first ?? ""
        }
        return ""
    }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeaderView(title: "Add Provider", contentPadding: SheetDimensions.contentPadding) {
                dismiss()
            }

            ScrollView {
                VStack(spacing: DesignSystem.Spacing.xl.value) {
                    providerTypeSection

                    if isCustomProvider {
                        customProviderSection
                    }

                    apiKeySection

                    if isCustomProvider {
                        modelsSection
                    }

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
        .onChange(of: selectedProviderType) { _, newValue in
            if let preConfigured = Provider.preConfiguredProviders.first(where: { $0.name == newValue }) {
                models = preConfigured.models

                // Suggest a unique name if this provider type is already configured
                if providerManager.isProviderTypeConfigured(newValue) {
                    suggestedProviderName = providerManager.suggestUniqueName(for: newValue)
                } else {
                    suggestedProviderName = ""
                }
            } else if newValue == "Custom" {
                models = []
                suggestedProviderName = ""
            } else {
                suggestedProviderName = ""
            }
        }
    }

    private var providerTypeSection: some View {
        VStack(spacing: DesignSystem.Spacing.large.value) {
            FormField(label: "Provider Type", systemImage: "server.rack") {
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

            if !selectedProviderType.isEmpty && !isCustomProvider && providerManager.isProviderTypeConfigured(selectedProviderType) {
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
                                    saveProvider()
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
    }

    private var customProviderSection: some View {
        VStack(spacing: DesignSystem.Spacing.large.value) {
            FormField(label: "Provider Name", systemImage: "tag") {
                TextInputField(
                    text: $customName,
                    placeholder: "My Custom Provider",
                    onSubmit: {
                        if canSave {
                            saveProvider()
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
                            saveProvider()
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

    private var modelsSection: some View {
        FormField(label: "Models", systemImage: "cpu") {
            VStack(spacing: DesignSystem.Spacing.medium.value) {
                HStack {
                    TextField("Add model", text: $newModel)
                        .textFieldStyle(.plain)
                        .onSubmit {
                            addModel()
                        }

                    Button("Add") {
                        addModel()
                    }
                    .disabled(newModel.isEmpty)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                .padding(DesignSystem.Spacing.base.value)
                .conditionalMaterial(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: DesignSystem.Radius.large.value))
                .overlay(
                    RoundedRectangle(cornerRadius: DesignSystem.Radius.large.value)
                        .stroke(Color.gray.opacity(DesignSystem.Opacity.light), lineWidth: DesignSystem.Layout.defaultStrokeWidth)
                )

                if !models.isEmpty {
                    VStack(spacing: DesignSystem.Spacing.small.value) {
                        ForEach(Array(models.enumerated()), id: \.offset) { _, model in
                            ModelRemoveRow(
                                model: model,
                                isHovered: hoveredModelButtons.contains(model),
                                onRemove: { removeModel(model) },
                                onHoverChange: { hovering in
                                    if hovering {
                                        hoveredModelButtons.insert(model)
                                    } else {
                                        hoveredModelButtons.remove(model)
                                    }
                                }
                            )
                        }
                    }
                }
            }
        }
    }

    private var testConnectionSection: some View {
        ApiConnectionTester(
            apiKey: apiKey,
            baseURL: currentBaseURL,
            model: currentModel
        )
    }

    private var saveButton: some View {
        Button("Save Provider") {
            saveProvider()
        }
        .disabled(!canSave)
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .frame(maxWidth: .infinity)
        .padding(.top, DesignSystem.Spacing.large.value)
    }

    private func addModel() {
        let trimmedModel = newModel.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedModel.isEmpty && !models.contains(trimmedModel) {
            models.append(trimmedModel)
            newModel = ""
        }
    }

    private func removeModel(_ model: String) {
        models.removeAll { $0 == model }
    }

    private func saveProvider() {
        do {
            let provider: Provider

            if isCustomProvider {
                provider = Provider(
                    name: customName,
                    baseURL: customBaseURL,
                    isCustom: true,
                    models: models,
                    selectedModel: models.first
                )
            } else {
                guard let preConfigured = Provider.preConfiguredProviders.first(where: { $0.name == selectedProviderType }) else {
                    errorMessage = "Invalid provider type selected"
                    showingError = true
                    return
                }

                // Use suggested name if provider is already configured, otherwise use original name
                let providerName = providerManager.isProviderTypeConfigured(selectedProviderType) && !suggestedProviderName.isEmpty
                    ? suggestedProviderName
                    : preConfigured.name

                provider = Provider(
                    name: providerName,
                    baseURL: preConfigured.baseURL,
                    isCustom: false,
                    models: preConfigured.models,
                    selectedModel: preConfigured.selectedModel
                )
            }

            try providerManager.addProvider(provider, apiKey: apiKey)
            dismiss()
        } catch {
            errorMessage = "Failed to save provider: \(error.localizedDescription)"
            showingError = true
        }
    }
}

struct ModelRemoveRow: View {
    let model: String
    let isHovered: Bool
    let onRemove: () -> Void
    let onHoverChange: (Bool) -> Void

    @State private var isButtonHovered = false

    var body: some View {
        HStack {
            Text(model)
                .font(DesignSystem.Typography.body.value)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button(action: onRemove) {
                SystemImage(
                    "minus.circle.fill",
                    size: DesignSystem.Size.iconMedium,
                    color: isHovered ? DesignSystem.Colors.destructive : DesignSystem.Colors.error
                )
            }
            .buttonStyle(.plain)
            .withHoverEffectAndCursor($isButtonHovered)
            .onChange(of: isButtonHovered) { _, newValue in
                onHoverChange(newValue)
            }
        }
        .padding(.horizontal, DesignSystem.Spacing.medium.value)
        .padding(.vertical, DesignSystem.Spacing.small.value)
        .conditionalMaterial(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.value))
    }
}
