import SwiftUI

struct ProviderCard: View {
    let provider: Provider
    let isSelected: Bool
    let isExpanded: Bool
    let onSelect: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void
    let onModelSelect: (String) -> Void
    let onAddModel: (String) -> Void
    let onRemoveModel: (String) -> Void
    let providerManager: ProviderConfigurationManager

    @State private var newModel: String = ""
    @State private var apiKey: String = ""
    @State private var baseURL: String = ""
    @State private var selectedModel: String = ""
    @State private var isApiKeyButtonHovered = false
    @State private var isModelsButtonHovered = false
    @State private var isMenuButtonHovered = false
    @State private var isAddModelButtonHovered = false

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: DesignSystem.Spacing.medium.value) {
                HStack(alignment: .top) {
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

                            if isSelected {
                                Text("Active")
                                    .font(.caption)
                                    .padding(.horizontal, DesignSystem.Spacing.xs.value)
                                    .padding(.vertical, 2)
                                    .background(.green.opacity(0.6))
                                    .foregroundColor(.primary)
                                    .clipShape(Capsule())
                            }

                            Spacer()

                            Text(provider.baseURL)
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }

                        if let selectedModel = provider.selectedModel {
                            Text("Model: \(selectedModel)")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }

                        if !provider.isCustom && isExpanded {
                            providerInfoSection
                                .transition(.asymmetric(
                                    insertion: .opacity.combined(with: .scale(scale: 0.95, anchor: .top)),
                                    removal: .opacity.combined(with: .scale(scale: 0.95, anchor: .top))
                                ))
                        }
                    }

                    Spacer()

                    HStack(spacing: DesignSystem.Spacing.small.value) {
                        Menu {
                            if !isSelected {
                                Button("Select Provider") {
                                    onSelect()
                                }
                            }

                            Button("Edit") {
                                onEdit()
                            }

                            Button("Delete", role: .destructive) {
                                onDelete()
                            }
                        } label: {
                            SystemImage(
                                "ellipsis.circle",
                                size: DesignSystem.Size.iconMedium,
                                color: isMenuButtonHovered ? DesignSystem.Colors.textPrimary : DesignSystem.Colors.textSecondary
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Provider options")
                        .accessibilityAddTraits(.isButton)
                        .withHoverEffectAndCursor($isMenuButtonHovered)
                    }
                }
            }
            .padding(DesignSystem.Spacing.base.value)

            if isExpanded {
                modelManagementSection
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .scale(scale: 0.95, anchor: .top)),
                        removal: .opacity.combined(with: .scale(scale: 0.95, anchor: .top))
                    ))
                    .padding(.horizontal, DesignSystem.Spacing.base.value)
                    .padding(.bottom, DesignSystem.Spacing.base.value)
                    .clipped()
            }
        }
        .background(
            RoundedRectangle(cornerRadius: DesignSystem.Radius.large.value)
                .fill(isSelected ? Color.accentColor.opacity(0.1) : Color(.controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: DesignSystem.Radius.large.value)
                .stroke(
                    isSelected ? Color.accentColor : Color.gray.opacity(DesignSystem.Opacity.light),
                    lineWidth: isSelected ? 2 : DesignSystem.Layout.defaultStrokeWidth
                )
        )
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .onTapGesture {
            withAnimation(.easeInOut(duration: 0.3)) {
                onSelect()
            }
        }
        .contextMenu {
            if !isSelected {
                Button("Select Provider") {
                    onSelect()
                }
            }

            Button("Edit") {
                onEdit()
            }

            Button("Delete", role: .destructive) {
                onDelete()
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: DesignSystem.Radius.large.value))
    }

    private var modelManagementSection: some View {
        VStack(spacing: DesignSystem.Spacing.medium.value) {
            Divider()

            VStack(spacing: DesignSystem.Spacing.medium.value) {
                HStack {
                    TextField("Add model", text: $newModel)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit {
                            addNewModel()
                        }

                    Button("Add") {
                        addNewModel()
                    }
                    .disabled(newModel.isEmpty)
                    .modifier(ConditionalHoverModifier(
                        isHovered: $isAddModelButtonHovered,
                        isEnabled: !newModel.isEmpty
                    ))
                }

                VStack(spacing: DesignSystem.Spacing.xs.value) {
                    ForEach(provider.models, id: \.self) { model in
                        ModelRow(
                            model: model,
                            isSelected: model == provider.selectedModel,
                            onSelect: {
                                onModelSelect(model)
                            },
                            onRemove: provider.models.count > 1 ? {
                                onRemoveModel(model)
                            } : nil
                        )
                    }
                }
            }

            Divider()

            ApiConnectionTester(
                apiKey: $apiKey,
                baseURL: $baseURL,
                model: $selectedModel
            )
        }
        .onAppear {
            updateBindingValues()
        }
        .onChange(of: provider) { _, _ in
            updateBindingValues()
        }
    }

    private func addNewModel() {
        let trimmedModel = newModel.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedModel.isEmpty {
            onAddModel(trimmedModel)
            newModel = ""
        }
    }

    private func updateBindingValues() {
        apiKey = providerManager.getApiKey(for: provider) ?? ""
        baseURL = provider.baseURL
        selectedModel = provider.selectedModel ?? ""
    }

    private var providerInfoSection: some View {
        HStack(spacing: DesignSystem.Spacing.small.value) {
            if let keyUrl = ProviderURLs.apiKeyUrls[provider.baseURL] {
                Button(action: {
                    if let url = URL(string: keyUrl) {
                        NSWorkspace.shared.open(url)
                    }
                }) {
                    HStack(spacing: DesignSystem.Spacing.xs.value) {
                        SystemImage(
                            "key.fill",
                            size: DesignSystem.Size.iconSmall,
                            color: isApiKeyButtonHovered ? DesignSystem.Colors.textPrimary : DesignSystem.Colors.textSecondary
                        )
                        Text("API Key")
                            .font(.caption)
                            .foregroundColor(isApiKeyButtonHovered ? DesignSystem.Colors.textPrimary : DesignSystem.Colors.textSecondary)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open API key page")
                .accessibilityAddTraits(.isButton)
                .withHoverEffectAndCursor($isApiKeyButtonHovered)
            }

            if let modelListUrl = ProviderURLs.modelListUrls[provider.baseURL] {
                Button(action: {
                    if let url = URL(string: modelListUrl) {
                        NSWorkspace.shared.open(url)
                    }
                }) {
                    HStack(spacing: DesignSystem.Spacing.xs.value) {
                        SystemImage(
                            "doc.text",
                            size: DesignSystem.Size.iconSmall,
                            color: isModelsButtonHovered ? DesignSystem.Colors.textPrimary : DesignSystem.Colors.textSecondary
                        )
                        Text("Models")
                            .font(.caption)
                            .foregroundColor(isModelsButtonHovered ? DesignSystem.Colors.textPrimary : DesignSystem.Colors.textSecondary)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open model list page")
                .accessibilityAddTraits(.isButton)
                .withHoverEffectAndCursor($isModelsButtonHovered)
            }
        }
    }
}
