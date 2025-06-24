import SwiftUI

struct ModelSelector: View {
    @EnvironmentObject private var providerManager: ProviderConfigurationManager
    @EnvironmentObject private var personaManager: PersonaManager
    @Environment(\.colorScheme) private var colorScheme
    @State private var searchText = ""
    @State private var selectedIndex = 0
    @State private var isClearButtonHovered = false
    @State private var isSettingsButtonHovered = false
    @State private var isAnimatingTabSwitch = false
    @State private var animationDirection: AnimationDirection = .none
    @State private var isDismissing = false
    @State private var isSearchFocused = false
    @Binding var selectorMode: SelectorMode
    @FocusState private var internalFocusState: Bool

    enum AnimationDirection {
        case none
        case leftToRight  // models → personas
        case rightToLeft  // personas → models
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
        self._selectorMode = selectorMode
        self.onModelSelected = onModelSelected
        self.onPersonaSelected = onPersonaSelected
        self.onDismiss = onDismiss
    }

    private var filteredProviders: [(Provider, [String])] {
        guard selectorMode == .models else { return [] }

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

    private var filteredPersonas: [Persona] {
        guard selectorMode == .personas else { return [] }

        let personas = personaManager.personas

        if searchText.isEmpty {
            return personas
        }

        let searchLower = searchText.lowercased()
        return personas.filter { persona in
            persona.name.lowercased().contains(searchLower)
        }
    }

    private var shouldShowNoneOption: Bool {
        guard selectorMode == .personas else { return false }

        if searchText.isEmpty {
            return true
        }

        let searchLower = searchText.lowercased()
        return "none".contains(searchLower)
    }

    private var allFilteredModels: [(Provider, String)] {
        guard selectorMode == .models else { return [] }

        var allModels: [(Provider, String)] = []
        for (provider, models) in filteredProviders {
            for model in models {
                allModels.append((provider, model))
            }
        }
        return allModels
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
                onSettingsPressed: openSettings
            )

            Rectangle()
                .fill(DesignSystem.Colors.border)
                .frame(height: DesignSystem.Layout.defaultStrokeWidth)
                .opacity(DesignSystem.Opacity.medium)

            if (selectorMode == .models && filteredProviders.isEmpty) || (selectorMode == .personas && filteredPersonas.isEmpty && !shouldShowNoneOption) {
                SelectorEmptyState(selectorMode: selectorMode, searchText: searchText)
            } else {
                ZStack {
                    if selectorMode == .models {
                        SelectorModelsList(
                            filteredProviders: filteredProviders,
                            selectedIndex: $selectedIndex,
                            onModelSelected: handleModelSelection
                        )
                        .transition(.asymmetric(
                            insertion: animationDirection == .rightToLeft ?
                                .move(edge: .leading).combined(with: .opacity) :
                                .move(edge: .trailing).combined(with: .opacity),
                            removal: animationDirection == .leftToRight ?
                                .move(edge: .leading).combined(with: .opacity) :
                                .move(edge: .trailing).combined(with: .opacity)
                        ))
                    } else {
                        SelectorPersonasList(
                            filteredPersonas: filteredPersonas,
                            shouldShowNoneOption: shouldShowNoneOption,
                            selectedIndex: $selectedIndex,
                            onPersonaSelected: handlePersonaSelection
                        )
                        .transition(.asymmetric(
                            insertion: animationDirection == .leftToRight ?
                                .move(edge: .trailing).combined(with: .opacity) :
                                .move(edge: .leading).combined(with: .opacity),
                            removal: animationDirection == .rightToLeft ?
                                .move(edge: .trailing).combined(with: .opacity) :
                                .move(edge: .leading).combined(with: .opacity)
                        ))
                    }
                }
                .clipped()
            }
        }
        .conditionalMaterial(.ultraThickMaterial)
        .clipShape(RoundedRectangle(cornerRadius: DesignSystem.Radius.large.value))
        .shadow(color: .black.opacity(DesignSystem.Opacity.light), radius: 20, x: 0, y: 10)
        .frame(maxWidth: 400, maxHeight: 350)
        .frame(minWidth: 280)
        .scaleEffect(isDismissing ? 0.95 : 1.0)
        .opacity(isDismissing ? 0.0 : 1.0)
        .animation(.easeInOut(duration: DesignSystem.Duration.hover.value), value: isDismissing)
        .onAppear {
            isSearchFocused = true
            internalFocusState = true
            updateSelectedIndex()
            setupNotifications()
        }
        .onDisappear {
            cleanupNotifications()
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
            // For escape key, dismiss immediately without delay
            isDismissing = true
            onDismiss()
            focusTextInput()
            return .handled
        }
        .onKeyPress(keys: ["p"], action: { press in
            if press.modifiers == .command {
                switchToPersonas()
                return .handled
            }
            return .ignored
        })
        .onKeyPress(keys: ["k"], action: { press in
            if press.modifiers == .command {
                switchToModels()
                return .handled
            }
            return .ignored
        })
        .onChange(of: selectorMode) { oldValue, newValue in
            searchText = ""
            updateSelectedIndex()
        }
        .onChange(of: searchText) { _, _ in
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
    }

    // MARK: - Helper Methods

    private func setupNotifications() {
        NotificationCenter.default.addObserver(
            forName: NSNotification.Name("DismissModelSelector"),
            object: nil,
            queue: .main
        ) { _ in
            // For notification-based dismissal (e.g., clicking outside), dismiss immediately
            isDismissing = true
            onDismiss()
            focusTextInput()
        }
    }

    private func cleanupNotifications() {
        NotificationCenter.default.removeObserver(self, name: NSNotification.Name("DismissModelSelector"), object: nil)
    }

    private func handleModeChange(from oldMode: SelectorMode, to newMode: SelectorMode) {
        if newMode == .personas {
            switchToPersonas()
        } else {
            switchToModels()
        }
    }

    private func handleModelSelection(provider: Provider, model: String) {
        isDismissing = true
        DispatchQueue.main.asyncAfter(deadline: .now() + DesignSystem.Duration.hover.value) {
            onModelSelected(provider, model)
            focusTextInputDelayed()
        }
    }

    private func handlePersonaSelection(persona: Persona?) {
        isDismissing = true
        DispatchQueue.main.asyncAfter(deadline: .now() + DesignSystem.Duration.hover.value) {
            onPersonaSelected(persona)
            focusTextInputDelayed()
        }
    }

    private func focusTextInput() {
        NotificationCenter.default.post(name: NSNotification.Name("FocusTextInput"), object: nil)
    }

    private func focusTextInputDelayed() {
        DispatchQueue.main.asyncAfter(deadline: .now() + DesignSystem.Duration.fast.value) {
            NotificationCenter.default.post(name: NSNotification.Name("FocusTextInput"), object: nil)
        }
    }

    private func dismissWithAnimation() {
        isDismissing = true
        DispatchQueue.main.asyncAfter(deadline: .now() + DesignSystem.Duration.hover.value) {
            onDismiss()
            focusTextInputDelayed()
        }
    }

    private func switchToPersonas() {
        guard selectorMode != .personas else { return }
        animationDirection = .leftToRight
        withAnimation(.easeInOut(duration: DesignSystem.Duration.standard.value)) {
            selectorMode = .personas
        }
    }

    private func switchToModels() {
        guard selectorMode != .models else { return }
        animationDirection = .rightToLeft
        withAnimation(.easeInOut(duration: DesignSystem.Duration.standard.value)) {
            selectorMode = .models
        }
    }

    private func updateSelectedIndex() {
        if selectorMode == .models {
            selectedIndex = findCurrentlySelectedModelIndex()
        } else {
            selectedIndex = findCurrentlySelectedPersonaIndex()
        }
    }

    private func findCurrentlySelectedModelIndex() -> Int {
        guard selectorMode == .models else { return 0 }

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

    private func findCurrentlySelectedPersonaIndex() -> Int {
        guard selectorMode == .personas else { return 0 }

        // If we're filtering (searchText not empty), auto-select first result
        if !searchText.isEmpty {
            // If "none" option is shown and matches search, select it
            if shouldShowNoneOption {
                return 0
            }
            // Otherwise select first persona if any exist
            return filteredPersonas.isEmpty ? -1 : (shouldShowNoneOption ? 1 : 0)
        }

        // If not searching, try to find currently selected persona
        guard let selectedPersona = personaManager.selectedPersona else {
            return shouldShowNoneOption ? 0 : -1
        }

        let personas = filteredPersonas
        for (index, persona) in personas.enumerated() {
            if persona.id == selectedPersona.id {
                return shouldShowNoneOption ? index + 1 : index
            }
        }
        return shouldShowNoneOption ? 0 : -1
    }

    private func moveSelection(_ direction: Int) {
        let totalItems = selectorMode == .models ? allFilteredModels.count : (filteredPersonas.count + (shouldShowNoneOption ? 1 : 0))
        guard totalItems > 0 else { return }

        selectedIndex = max(0, min(totalItems - 1, selectedIndex + direction))
    }

    private func selectCurrentItem() {
        if selectorMode == .models {
            let allModels = allFilteredModels
            guard selectedIndex < allModels.count else { return }
            let (provider, model) = allModels[selectedIndex]
            handleModelSelection(provider: provider, model: model)
        } else {
            if shouldShowNoneOption && selectedIndex == 0 {
                handlePersonaSelection(persona: nil)
            } else {
                let personaIndex = shouldShowNoneOption ? selectedIndex - 1 : selectedIndex
                if personaIndex >= 0 && personaIndex < filteredPersonas.count {
                    let persona = filteredPersonas[personaIndex]
                    handlePersonaSelection(persona: persona)
                }
            }
        }
    }

    private func openSettings() {
        dismissWithAnimation()
        DispatchQueue.main.asyncAfter(deadline: .now() + DesignSystem.Duration.standard.value) {
            let settingsTab = selectorMode == .models ? "Providers" : "Personas"
            NotificationCenter.default.post(
                name: NSNotification.Name("OpenSettings"),
                object: nil,
                userInfo: ["tab": settingsTab]
            )
        }
    }
}

#Preview {
    ModelSelector(
        selectorMode: .constant(.models),
        onModelSelected: { _, _ in },
        onPersonaSelected: { _ in },
        onDismiss: { }
    )
    .environmentObject(ProviderConfigurationManager.shared)
    .environmentObject(PersonaManager.shared)
}
