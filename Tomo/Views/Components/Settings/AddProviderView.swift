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
                        CustomProviderFieldsSection(
                            customName: $customName,
                            customBaseURL: $customBaseURL,
                            canSave: canSave,
                            onSave: { saveProvider() }
                        )
                    }

                    ApiKeyFormSection(
                        apiKey: $apiKey,
                        isApiKeyVisible: $isApiKeyVisible,
                        selectedProviderType: selectedProviderType,
                        isCustomProvider: isCustomProvider,
                        canSave: canSave,
                        onSave: { saveProvider() }
                    )

                    if isCustomProvider {
                        modelsSection
                    }

                    if canTestConnection {
                        ApiConnectionTester(
                            apiKey: apiKey,
                            baseURL: currentBaseURL,
                            model: currentModel
                        )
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
                ProviderTypePicker(
                    selectedProviderType: $selectedProviderType,
                    preConfiguredTypes: preConfiguredTypes,
                    providerManager: providerManager
                )
            }

            if !selectedProviderType.isEmpty && !isCustomProvider && providerManager.isProviderTypeConfigured(selectedProviderType) {
                DuplicateProviderInfoPanel(
                    suggestedProviderName: $suggestedProviderName,
                    selectedProviderType: selectedProviderType,
                    canSave: canSave,
                    onSave: { saveProvider() }
                )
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
        if !trimmedModel.isEmpty, !models.contains(trimmedModel) {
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
