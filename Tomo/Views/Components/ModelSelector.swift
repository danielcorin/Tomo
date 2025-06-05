import SwiftUI

struct ModelSelector: View {
    @EnvironmentObject private var providerManager: ProviderConfigurationManager
    @Environment(\.colorScheme) private var colorScheme
    @State private var searchText = ""
    @State private var selectedIndex = 0
    @State private var isClearButtonHovered = false
    @State private var isSettingsButtonHovered = false
    @FocusState private var isSearchFocused: Bool

    let onModelSelected: (Provider, String) -> Void
    let onDismiss: () -> Void

    private var filteredProviders: [(Provider, [String])] {
        let providers = providerManager.providers

        if searchText.isEmpty {
            return providers.map { ($0, $0.models) }
        }

        let searchLower = searchText.lowercased()
        var filtered: [(Provider, [String])] = []

        for provider in providers {
            let providerMatches = provider.name.lowercased().contains(searchLower)
            let matchingModels = provider.models.filter { model in
                model.lowercased().contains(searchLower)
            }

            if providerMatches || !matchingModels.isEmpty {
                let modelsToShow = providerMatches ? provider.models : matchingModels
                filtered.append((provider, modelsToShow))
            }
        }

        return filtered
    }

    private var allFilteredModels: [(Provider, String)] {
        var allModels: [(Provider, String)] = []
        for (provider, models) in filteredProviders {
            for model in models {
                allModels.append((provider, model))
            }
        }
        return allModels
    }

    private func findCurrentlySelectedModelIndex() -> Int {
        guard let selectedProviderId = providerManager.selectedProviderId,
              let selectedProvider = providerManager.providers.first(where: { $0.id == selectedProviderId }),
              let selectedModel = selectedProvider.selectedModel else {
            return 0
        }

        let allModels = allFilteredModels
        for (index, (provider, model)) in allModels.enumerated() {
            if provider.id == selectedProviderId && model == selectedModel {
                return index
            }
        }
        return 0
    }

    var body: some View {
        VStack(spacing: 0) {
            searchField

            // Visual separator between search and list
            Rectangle()
                .fill(DesignSystem.Colors.border)
                .frame(height: DesignSystem.Layout.defaultStrokeWidth)
                .opacity(DesignSystem.Opacity.medium)

            if filteredProviders.isEmpty {
                emptyState
            } else {
                modelsList
            }
        }
        .conditionalMaterial(.ultraThickMaterial)
        .clipShape(RoundedRectangle(cornerRadius: DesignSystem.Radius.large.value))
        .shadow(color: .black.opacity(0.2), radius: 20, x: 0, y: 10)
        .frame(maxWidth: 400, maxHeight: 300)
        .frame(minWidth: 280)
        .onAppear {
            isSearchFocused = true
            selectedIndex = findCurrentlySelectedModelIndex()
        }
        .onKeyPress(.upArrow) {
            moveSelection(-1)
            return .handled
        }
        .onKeyPress(.downArrow) {
            moveSelection(1)
            return .handled
        }
        .onKeyPress(.return) {
            selectCurrentModel()
            return .handled
        }
        .onKeyPress(.escape) {
            onDismiss()
            return .handled
        }
    }

    private var searchField: some View {
        HStack(spacing: DesignSystem.Spacing.medium.value) {
            HStack(spacing: DesignSystem.Spacing.small.value) {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(DesignSystem.Colors.textSecondary)
                    .font(.system(size: DesignSystem.Size.iconMedium))

                TextField("Search models and providers...", text: $searchText)
                    .textFieldStyle(.plain)
                    .focused($isSearchFocused)
                    .font(DesignSystem.Typography.body.value)
                    .foregroundColor(DesignSystem.Colors.textPrimary)
                    .onSubmit {
                        selectCurrentModel()
                    }
                    .onChange(of: searchText) { _, _ in
                        selectedIndex = findCurrentlySelectedModelIndex()
                    }

                if !searchText.isEmpty {
                    Button(action: { searchText = "" }) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(isClearButtonHovered ? DesignSystem.Colors.textPrimary : DesignSystem.Colors.textSecondary)
                            .font(.system(size: DesignSystem.Size.iconMedium))
                    }
                    .buttonStyle(.plain)
                    .withHoverEffectAndCursor($isClearButtonHovered)
                }
            }
            .padding(.horizontal, DesignSystem.Spacing.medium.value)
            .padding(.vertical, DesignSystem.Spacing.small.value)
            .conditionalMaterial(.ultraThinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.value))

            Button(action: openSettings) {
                Image(systemName: "gearshape.fill")
                    .foregroundColor(isSettingsButtonHovered ? DesignSystem.Colors.textPrimary : DesignSystem.Colors.textSecondary)
                    .font(.system(size: DesignSystem.Size.iconMedium))
            }
            .buttonStyle(.plain)
            .padding(DesignSystem.Spacing.small.value)
            .conditionalMaterial(.ultraThinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.value))
            .withHoverEffectAndCursor($isSettingsButtonHovered)
        }
        .padding(.horizontal, DesignSystem.Spacing.medium.value)
        .padding(.vertical, DesignSystem.Spacing.medium.value)
    }

    private var emptyState: some View {
        VStack(spacing: DesignSystem.Spacing.medium.value) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: DesignSystem.Size.iconXLarge))
                .foregroundColor(DesignSystem.Colors.textSecondary)

            Text("No models found")
                .font(DesignSystem.Typography.headline.value)
                .foregroundColor(DesignSystem.Colors.textSecondary)

            Text("Try adjusting your search terms")
                .font(DesignSystem.Typography.body.value)
                .foregroundColor(DesignSystem.Colors.textSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var modelsList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(filteredProviders.enumerated()), id: \.offset) { providerIndex, providerData in
                        let (provider, models) = providerData

                        providerSection(provider: provider, models: models, providerIndex: providerIndex)
                    }
                }
                .padding(.horizontal, DesignSystem.Spacing.medium.value)
                .padding(.bottom, DesignSystem.Spacing.medium.value)
                .padding(.top, DesignSystem.Spacing.small.value)
            }
            .scrollIndicators(.hidden)
            .onAppear {
                // Scroll to the currently selected model when the list appears
                let currentIndex = findCurrentlySelectedModelIndex()
                if currentIndex > 0 {
                    // Use a longer delay to ensure the view is fully laid out
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                        withAnimation(.easeInOut(duration: 0.3)) {
                            proxy.scrollTo("model-\(currentIndex)", anchor: .center)
                        }
                    }
                }
            }
            .onChange(of: selectedIndex) { _, newIndex in
                withAnimation(.easeInOut(duration: 0.2)) {
                    proxy.scrollTo("model-\(newIndex)", anchor: .center)
                }
            }
            .onChange(of: searchText) { _, _ in
                // When search changes, scroll to the newly selected model if it exists
                let currentIndex = findCurrentlySelectedModelIndex()
                if currentIndex >= 0 && !allFilteredModels.isEmpty {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            proxy.scrollTo("model-\(currentIndex)", anchor: .center)
                        }
                    }
                }
            }
        }
    }

    private func providerSection(provider: Provider, models: [String], providerIndex: Int) -> some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.xs.value) {
            HStack {
                Text(provider.name)
                    .font(DesignSystem.Typography.headline.value)
                    .fontWeight(.semibold)
                    .foregroundColor(DesignSystem.Colors.textPrimary)

                if provider.isCustom {
                    Text("Custom")
                        .font(.caption)
                        .padding(.horizontal, DesignSystem.Spacing.xs.value)
                        .padding(.vertical, 2)
                        .background(.secondary.opacity(0.2))
                        .clipShape(Capsule())
                }

                if provider.id == providerManager.selectedProviderId {
                    Text("Active")
                        .font(.caption)
                        .padding(.horizontal, DesignSystem.Spacing.xs.value)
                        .padding(.vertical, 2)
                        .background(.green.opacity(0.6))
                        .foregroundColor(.primary)
                        .clipShape(Capsule())
                }

                Spacer()
            }
            .padding(.top, providerIndex == 0 ? 0 : DesignSystem.Spacing.medium.value)
            .padding(.bottom, DesignSystem.Spacing.xs.value)

            ForEach(Array(models.enumerated()), id: \.offset) { modelIndex, model in
                let globalIndex = getGlobalIndex(providerIndex: providerIndex, modelIndex: modelIndex)

                modelRow(provider: provider, model: model, isSelected: globalIndex == selectedIndex)
                    .id("model-\(globalIndex)")
                    .onTapGesture {
                        selectedIndex = globalIndex
                        selectCurrentModel()
                    }
            }
        }
    }

    private func modelRow(provider: Provider, model: String, isSelected: Bool) -> some View {
        ModelRowView(provider: provider, model: model, isSelected: isSelected)
    }

    private func getGlobalIndex(providerIndex: Int, modelIndex: Int) -> Int {
        var index = 0
        for i in 0..<providerIndex {
            index += filteredProviders[i].1.count
        }
        return index + modelIndex
    }

    private func moveSelection(_ direction: Int) {
        let totalModels = allFilteredModels.count
        guard totalModels > 0 else { return }

        selectedIndex = max(0, min(totalModels - 1, selectedIndex + direction))
    }

    private func selectCurrentModel() {
        let allModels = allFilteredModels
        guard selectedIndex < allModels.count else { return }

        let (provider, model) = allModels[selectedIndex]
        onModelSelected(provider, model)

        // Focus the main app's input field after selection
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            NotificationCenter.default.post(name: NSNotification.Name("FocusTextInput"), object: nil)
        }
    }

    private func openSettings() {
        onDismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            providerManager.objectWillChange.send()
            NotificationCenter.default.post(name: NSNotification.Name("OpenSettings"), object: nil)
        }
    }
}

struct ModelRowView: View {
    let provider: Provider
    let model: String
    let isSelected: Bool
    @State private var isHovered = false
    @EnvironmentObject private var providerManager: ProviderConfigurationManager

    var body: some View {
        HStack {
            Text(model)
                .font(DesignSystem.Typography.body.value)
                .foregroundColor(DesignSystem.Colors.textPrimary)

            Spacer()

            if provider.selectedModel == model && provider.id == providerManager.selectedProviderId {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(.accentColor)
                    .font(.system(size: DesignSystem.Size.iconMedium))
            }
        }
        .padding(.horizontal, DesignSystem.Spacing.medium.value)
        .padding(.vertical, DesignSystem.Spacing.small.value)
        .background(
            RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.value)
                .fill(backgroundFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.value)
                .stroke(borderColor, lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.15)) {
                isHovered = hovering
            }
        }
    }

    private var backgroundFill: Color {
        if isSelected {
            return Color.accentColor.opacity(0.2)
        } else if isHovered {
            return Color.accentColor.opacity(0.08)
        } else {
            return Color.clear
        }
    }

    private var borderColor: Color {
        if isSelected {
            return Color.accentColor
        } else if isHovered {
            return Color.accentColor.opacity(0.3)
        } else {
            return Color.clear
        }
    }
}

#Preview {
    ModelSelector(
        onModelSelected: { _, _ in },
        onDismiss: { }
    )
    .environmentObject(ProviderConfigurationManager.shared)
}
