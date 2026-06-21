import SwiftUI

struct ModelSelector: View {
    @EnvironmentObject private var providerManager: ProviderConfigurationManager
    @EnvironmentObject private var personaManager: PersonaManager
    @EnvironmentObject private var appState: AppState
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.openSettings) private var openSettings
    @State private var searchText = ""
    @State private var debouncedSearchText = ""
    @State private var searchDebounceTask: Task<Void, Never>?
    @State private var selectedIndex = 0
    @State private var isClearButtonHovered = false
    @State private var isSettingsButtonHovered = false
    @State private var animationDirection: AnimationDirection = .none
    @State private var isSearchFocused = false
    @Binding var selectorMode: SelectorMode
    @FocusState private var internalFocusState: Bool

    enum AnimationDirection {
        case none
        case leftToRight
        case rightToLeft
    }

    let onModelSelected: (Provider, String) -> Void
    let onPersonaSelected: (Persona?) -> Void
    let onDismiss: () -> Void

    init(
        selectorMode: Binding<SelectorMode>,
        onModelSelected: @escaping (Provider, String) -> Void,
        onPersonaSelected: @escaping (Persona?) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        _selectorMode = selectorMode
        self.onModelSelected = onModelSelected
        self.onPersonaSelected = onPersonaSelected
        self.onDismiss = onDismiss
    }

    var body: some View {
        VStack(spacing: 0) {
            SelectorTabControl(
                selectorMode: $selectorMode,
                onModeChanged: handleModeChange
            )

            SelectorSearchField(
                searchText: $searchText,
                selectorMode: selectorMode,
                isSearchFocused: $isSearchFocused,
                isClearButtonHovered: $isClearButtonHovered,
                isSettingsButtonHovered: $isSettingsButtonHovered,
                onSubmit: selectCurrentItem,
                onSettingsPressed: openSettingsTab
            )

            Rectangle()
                .fill(DesignSystem.Colors.border)
                .frame(height: DesignSystem.Layout.defaultStrokeWidth)
                .opacity(DesignSystem.Opacity.medium)

            SelectorContentView(
                selectorMode: selectorMode,
                filteredProviders: filteredProviders,
                filteredPersonas: filteredPersonas,
                shouldShowNoneOption: shouldShowNoneOption,
                animationDirection: animationDirection,
                searchText: debouncedSearchText,
                selectedIndex: $selectedIndex,
                onModelSelected: handleModelSelection,
                onPersonaSelected: handlePersonaSelection
            )
        }
        .conditionalMaterial(.ultraThickMaterial)
        .clipShape(RoundedRectangle(cornerRadius: DesignSystem.Radius.large.value))
        .shadow(color: .black.opacity(DesignSystem.Opacity.light), radius: 20, x: 0, y: 10)
        .frame(maxWidth: 400, maxHeight: 350)
        .frame(minWidth: 280)
        .focused($internalFocusState)
        .onAppear {
            DispatchQueue.main.async {
                isSearchFocused = true
                internalFocusState = true
            }
            updateSelectedIndex()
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
            selectCurrentItem()
            return .handled
        }
        .onKeyPress(.escape) {
            onDismiss()
            focusTextInput()
            return .handled
        }
        .onKeyPress(keys: ["p"], action: { press in
            if press.modifiers == .command {
                switchToMode(.personas)
                return .handled
            }
            return .ignored
        })
        .onKeyPress(keys: ["k"], action: { press in
            if press.modifiers == .command {
                switchToMode(.models)
                return .handled
            }
            return .ignored
        })
        .onChange(of: selectorMode) { _, _ in
            searchDebounceTask?.cancel()
            searchText = ""
            debouncedSearchText = ""
            updateSelectedIndex()
            DispatchQueue.main.async {
                isSearchFocused = true
                internalFocusState = true
            }
        }
        .onChange(of: searchText) { _, newValue in
            searchDebounceTask?.cancel()
            if newValue.isEmpty {
                debouncedSearchText = ""
                return
            }
            searchDebounceTask = Task {
                try? await Task.sleep(nanoseconds: 200_000_000)
                guard !Task.isCancelled else { return }
                debouncedSearchText = newValue
            }
        }
        .onChange(of: debouncedSearchText) { _, _ in
            updateSelectedIndex()
        }
        .onChange(of: isSearchFocused) { _, newValue in
            internalFocusState = newValue
        }
        .onChange(of: internalFocusState) { _, newValue in
            isSearchFocused = newValue
        }
        .onChange(of: personaManager.selectedPersona) { _, _ in
            if selectorMode == .personas {
                updateSelectedIndex()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .dismissModelSelector)) { _ in
            onDismiss()
            focusTextInput()
        }
        .onReceive(NotificationCenter.default.publisher(for: .switchToModels)) { _ in
            switchToMode(.models)
        }
        .onReceive(NotificationCenter.default.publisher(for: .switchToPersonas)) { _ in
            switchToMode(.personas)
        }
    }

    private var filteredProviders: [(Provider, [String])] {
        guard selectorMode == .models else { return [] }
        let providers = providerManager.providers
        if debouncedSearchText.isEmpty {
            return providers.map { ($0, $0.models) }
        }
        let searchLower = debouncedSearchText.lowercased()
        var filtered: [(Provider, [String])] = []
        for provider in providers {
            let providerMatches = provider.name.lowercased().contains(searchLower)
            let matchingModels = provider.models.filter { $0.lowercased().contains(searchLower) }
            if providerMatches || !matchingModels.isEmpty {
                filtered.append((provider, providerMatches ? provider.models : matchingModels))
            }
        }
        return filtered
    }

    private var filteredPersonas: [Persona] {
        guard selectorMode == .personas else { return [] }
        let personas = personaManager.personas
        if debouncedSearchText.isEmpty { return personas }
        let searchLower = debouncedSearchText.lowercased()
        return personas.filter { $0.name.lowercased().contains(searchLower) }
    }

    private var shouldShowNoneOption: Bool {
        guard selectorMode == .personas else { return false }
        if debouncedSearchText.isEmpty { return true }
        return "none".contains(debouncedSearchText.lowercased())
    }

    private var allFilteredModels: [(Provider, String)] {
        guard selectorMode == .models else { return [] }
        return ModelSelectorIndexing.flattenedModels(from: filteredProviders)
    }

    private func handleModeChange(from _: SelectorMode, to newMode: SelectorMode) {
        switchToMode(newMode)
    }

    private func handleModelSelection(provider: Provider, model: String) {
        onModelSelected(provider, model)
        focusTextInput()
    }

    private func handlePersonaSelection(persona: Persona?) {
        onPersonaSelected(persona)
        focusTextInput()
    }

    private func focusTextInput() {
        NotificationCenter.default.post(name: .focusTextInput, object: nil)
    }

    private func switchToMode(_ mode: SelectorMode) {
        guard selectorMode != mode else { return }
        animationDirection = mode == .personas ? .leftToRight : .rightToLeft
        withAnimation(.easeInOut(duration: DesignSystem.Duration.standard.value)) {
            selectorMode = mode
        }
        DispatchQueue.main.async {
            isSearchFocused = true
            internalFocusState = true
        }
    }

    private func updateSelectedIndex() {
        selectedIndex = selectorMode == .models ? findCurrentlySelectedModelIndex() : findCurrentlySelectedPersonaIndex()
    }

    private func findCurrentlySelectedModelIndex() -> Int {
        guard selectorMode == .models,
              let selectedProviderId = providerManager.selectedProviderId,
              let selectedProvider = providerManager.providers.first(where: { $0.id == selectedProviderId })
        else { return 0 }
        return ModelSelectorIndexing.currentlySelectedModelIndex(
            in: filteredProviders,
            selectedProviderId: selectedProviderId,
            selectedModel: selectedProvider.selectedModel
        )
    }

    private func findCurrentlySelectedPersonaIndex() -> Int {
        guard selectorMode == .personas else { return 0 }
        if personaManager.personas.isEmpty { return 0 }
        if !debouncedSearchText.isEmpty && !filteredPersonas.isEmpty {
            return shouldShowNoneOption ? 1 : 0
        }
        return personaManager.findSelectedPersonaIndex(in: filteredPersonas, shouldShowNoneOption: shouldShowNoneOption)
    }

    private func moveSelection(_ direction: Int) {
        let totalItems: Int
        if selectorMode == .models {
            totalItems = allFilteredModels.count
        } else {
            totalItems = personaManager.personas.isEmpty ? 1 : filteredPersonas.count + (shouldShowNoneOption ? 1 : 0)
        }
        guard totalItems > 0 else { return }
        selectedIndex = max(0, min(totalItems - 1, selectedIndex + direction))
    }

    private func selectCurrentItem() {
        if selectorMode == .models {
            let allModels = allFilteredModels
            guard selectedIndex < allModels.count else { return }
            let (provider, model) = allModels[selectedIndex]
            handleModelSelection(provider: provider, model: model)
        } else if personaManager.personas.isEmpty {
            if selectedIndex == 0 { openSettingsTab() }
        } else if shouldShowNoneOption, selectedIndex == 0 {
            handlePersonaSelection(persona: nil)
        } else {
            let personaIndex = shouldShowNoneOption ? selectedIndex - 1 : selectedIndex
            if personaIndex >= 0, personaIndex < filteredPersonas.count {
                handlePersonaSelection(persona: filteredPersonas[personaIndex])
            }
        }
    }

    private func openSettingsTab() {
        let settingsTab = selectorMode == .models ? "Providers" : "Personas"
        DispatchQueue.main.async {
            appState.openSettingsTab(settingsTab)
            openSettings()
        }
        onDismiss()
        focusTextInput()
    }
}

#Preview {
    ModelSelector(
        selectorMode: .constant(.models),
        onModelSelected: { _, _ in },
        onPersonaSelected: { _ in },
        onDismiss: {}
    )
    .environmentObject(ProviderConfigurationManager.shared)
    .environmentObject(PersonaManager.shared)
    .environmentObject(AppState.shared)
}
