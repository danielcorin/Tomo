import SwiftUI

struct ProviderConfigurationView: View {
    @EnvironmentObject private var providerManager: ProviderConfigurationManager
    @State private var showingAddProvider = false
    @State private var showingDeleteAlert = false
    @State private var providerToDelete: Provider?
    @State private var providerToEdit: Provider?
    @State private var expandedProviderId: UUID?

    let contentPadding: CGFloat

    var body: some View {
        VStack(spacing: DesignSystem.Spacing.large.value) {
            if providerManager.providers.isEmpty {
                emptyStateView
            } else {
                ScrollView {
                    ScrollViewReader { proxy in
                        providersListView
                            .onChange(of: expandedProviderId) { oldValue, newValue in
                                if let expandedId = newValue {
                                    withAnimation(.easeInOut(duration: 0.3)) {
                                        proxy.scrollTo(expandedId, anchor: .center)
                                    }
                                }
                            }
                    }
                }
            }

            addProviderButton
                .padding(.horizontal, contentPadding)
        }
        .sheet(isPresented: $showingAddProvider) {
            AddProviderView()
                .environmentObject(providerManager)
        }
        .sheet(item: $providerToEdit) { provider in
            EditProviderView(provider: provider)
                .environmentObject(providerManager)
        }
        .alert("Delete Provider", isPresented: $showingDeleteAlert) {
            Button("Cancel", role: .cancel) { }
                .keyboardShortcut(.defaultAction)
            Button("Delete", role: .destructive) {
                if let provider = providerToDelete {
                    try? providerManager.deleteProvider(provider)
                }
            }
        } message: {
            if let provider = providerToDelete {
                Text("Are you sure you want to delete \(provider.name)? This action cannot be undone.")
            }
        }
        .onAppear {
            expandedProviderId = providerManager.selectedProviderId
        }
    }

    private var emptyStateView: some View {
        VStack(spacing: DesignSystem.Spacing.medium.value) {
            SystemImage(
                "server.rack",
                size: DesignSystem.Size.iconLarge * 2,
                color: DesignSystem.Colors.textSecondary
            )

            Text("No Providers Configured")
                .font(.headline)
                .foregroundColor(DesignSystem.Colors.textSecondary)

            Text("Add a provider to start using Tomo")
                .font(.subheadline)
                .foregroundColor(DesignSystem.Colors.textSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(DesignSystem.Spacing.xxl.value)
    }

    private var providersListView: some View {
        VStack(spacing: DesignSystem.Spacing.medium.value) {
            ForEach(providerManager.providers) { provider in
                ProviderCard(
                    provider: provider,
                    isSelected: provider.id == providerManager.selectedProviderId,
                    isExpanded: provider.id == expandedProviderId,
                    onSelect: {
                        if provider.id == expandedProviderId {
                            expandedProviderId = nil
                        } else {
                            providerManager.selectProvider(provider)
                            expandedProviderId = provider.id
                        }
                    },
                    onEdit: {
                        providerToEdit = provider
                    },
                    onDelete: {
                        providerToDelete = provider
                        showingDeleteAlert = true
                    },
                    onModelSelect: { model in
                        providerManager.selectModelForProvider(provider.id, model: model)
                    },
                    onAddModel: { model in
                        providerManager.addModelToProvider(provider.id, model: model)
                    },
                    onRemoveModel: { model in
                        providerManager.removeModelFromProvider(provider.id, model: model)
                    },
                    providerManager: providerManager
                )
                .id(provider.id)
            }
        }
    }

    private var addProviderButton: some View {
        Button("Add Provider") {
            showingAddProvider = true
        }
        .buttonStyle(.borderedProminent)
        .frame(maxWidth: .infinity)
    }
}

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
                .withHoverEffectAndCursor($isModelsButtonHovered)
            }
        }
    }
}

struct ModelRow: View {
    let model: String
    let isSelected: Bool
    let onSelect: () -> Void
    let onRemove: (() -> Void)?

    @State private var isHovered = false

    var body: some View {
        HStack {
            HStack {
                SystemImage(
                    isSelected ? "checkmark.circle.fill" : "circle",
                    size: DesignSystem.Size.iconMedium,
                    color: isSelected ? .accentColor : DesignSystem.Colors.textSecondary
                )

                Text(model)
                    .font(.callout)
                    .foregroundColor(isSelected ? .primary : .secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if let onRemove = onRemove {
                Button(action: onRemove) {
                    SystemImage(
                        "trash",
                        size: DesignSystem.Size.iconSmall,
                        color: isHovered ? DesignSystem.Colors.destructive : DesignSystem.Colors.textSecondary
                    )
                }
                .buttonStyle(.plain)
                .frame(width: DesignSystem.Size.iconLarge, height: DesignSystem.Size.iconLarge)

                .contentShape(Circle())
                .withHoverEffectAndCursor($isHovered)
            }
        }
        .padding(.horizontal, DesignSystem.Spacing.base.value)
        .padding(.vertical, DesignSystem.Spacing.small.value)
        .background(
            RoundedRectangle(cornerRadius: DesignSystem.Radius.base.value)
                .fill(isSelected ? Color.accentColor.opacity(0.3) : Color.clear)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            onSelect()
        }
        .contextMenu {
            if !isSelected {
                Button("Select Model") {
                    onSelect()
                }
            }

            Button("Copy Model Name") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(model, forType: .string)
            }

            if let onRemove = onRemove {
                Button("Delete Model", role: .destructive) {
                    onRemove()
                }
            }
        }
    }
}
