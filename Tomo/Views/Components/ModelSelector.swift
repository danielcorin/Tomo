import SwiftUI

struct ModelSelector: View {
    @EnvironmentObject private var providerManager: ProviderConfigurationManager
    @EnvironmentObject private var personaManager: PersonaManager
    @Environment(\.colorScheme) private var colorScheme
    @State private var searchText = ""
    @State private var selectedIndex = 0
    @State private var isClearButtonHovered = false
    @State private var isSettingsButtonHovered = false
    @Binding var selectorMode: SelectorMode
    @FocusState private var isSearchFocused: Bool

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

        guard let selectedPersona = personaManager.selectedPersona else {
            return shouldShowNoneOption ? 0 : -1 // "None" is at index 0 if shown, otherwise not available
        }

        let personas = filteredPersonas
        for (index, persona) in personas.enumerated() {
            if persona.id == selectedPersona.id {
                return shouldShowNoneOption ? index + 1 : index // Offset by 1 if "None" is shown
            }
        }
        return shouldShowNoneOption ? 0 : -1
    }

    var body: some View {
        VStack(spacing: 0) {
            // Segmented control for switching between models and personas
            segmentedControl

            searchField

            // Visual separator between search and list
            Rectangle()
                .fill(DesignSystem.Colors.border)
                .frame(height: DesignSystem.Layout.defaultStrokeWidth)
                .opacity(DesignSystem.Opacity.medium)

            if (selectorMode == .models && filteredProviders.isEmpty) || (selectorMode == .personas && filteredPersonas.isEmpty && !shouldShowNoneOption) {
                emptyState
            } else {
                if selectorMode == .models {
                    modelsList
                } else {
                    personasList
                }
            }
        }
        .conditionalMaterial(.ultraThickMaterial)
        .clipShape(RoundedRectangle(cornerRadius: DesignSystem.Radius.large.value))
        .shadow(color: .black.opacity(0.2), radius: 20, x: 0, y: 10)
        .frame(maxWidth: 400, maxHeight: 350)
        .frame(minWidth: 280)
        .onAppear {
            isSearchFocused = true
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
            return .handled
        }
        .onChange(of: selectorMode) { _, _ in
            searchText = ""
            updateSelectedIndex()
        }
    }

    private var segmentedControl: some View {
        HStack(spacing: DesignSystem.Spacing.xs.value) {
            ForEach(SelectorMode.allCases, id: \.self) { mode in
                SelectorTabButton(
                    title: mode.rawValue,
                    isSelected: selectorMode == mode,
                    action: {
                        selectorMode = mode
                    }
                )
            }
        }
        .padding(.horizontal, DesignSystem.Spacing.medium.value)
        .padding(.vertical, DesignSystem.Spacing.small.value)
    }

    private var searchField: some View {
        HStack(spacing: DesignSystem.Spacing.medium.value) {
            HStack(spacing: DesignSystem.Spacing.small.value) {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(DesignSystem.Colors.textSecondary)
                    .font(.system(size: DesignSystem.Size.iconMedium))

                TextField(selectorMode == .models ? "Search models and providers..." : "Search personas...", text: $searchText)
                    .textFieldStyle(.plain)
                    .focused($isSearchFocused)
                    .font(DesignSystem.Typography.body.value)
                    .foregroundColor(DesignSystem.Colors.textPrimary)
                    .onSubmit {
                        selectCurrentItem()
                    }
                    .onChange(of: searchText) { _, _ in
                        updateSelectedIndex()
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
            Image(systemName: selectorMode == .models ? "magnifyingglass" : "person.crop.circle")
                .font(.system(size: DesignSystem.Size.iconXLarge))
                .foregroundColor(DesignSystem.Colors.textSecondary)

            Text(selectorMode == .models ? "No models found" : "No personas found")
                .font(DesignSystem.Typography.headline.value)
                .foregroundColor(DesignSystem.Colors.textSecondary)

            Text(selectorMode == .models ? "Try adjusting your search terms" :
                 searchText.isEmpty ? "Create personas in Settings" : "Try adjusting your search terms")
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

    private var personasList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: DesignSystem.Spacing.small.value) {
                    // "None" option for clearing persona selection - at the top (if matches search)
                    if shouldShowNoneOption {
                        personaRow(persona: nil, isSelected: selectedIndex == 0)
                            .id("persona-none")
                            .onTapGesture {
                                selectedIndex = 0
                                selectCurrentItem()
                            }
                    }

                    ForEach(Array(filteredPersonas.enumerated()), id: \.offset) { index, persona in
                        let adjustedIndex = shouldShowNoneOption ? index + 1 : index
                        personaRow(persona: persona, isSelected: adjustedIndex == selectedIndex)
                            .id("persona-\(adjustedIndex)")
                            .onTapGesture {
                                selectedIndex = adjustedIndex
                                selectCurrentItem()
                            }
                    }
                }
                .padding(.horizontal, DesignSystem.Spacing.medium.value)
                .padding(.bottom, DesignSystem.Spacing.medium.value)
                .padding(.top, DesignSystem.Spacing.small.value)
            }
            .scrollIndicators(.hidden)
            .onAppear {
                let currentIndex = findCurrentlySelectedPersonaIndex()
                if currentIndex >= 0 {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                        withAnimation(.easeInOut(duration: 0.3)) {
                            proxy.scrollTo("persona-\(currentIndex)", anchor: .center)
                        }
                    }
                }
            }
            .onChange(of: selectedIndex) { _, newIndex in
                withAnimation(.easeInOut(duration: 0.2)) {
                    if shouldShowNoneOption && newIndex == 0 {
                        proxy.scrollTo("persona-none", anchor: .center)
                    } else {
                        let adjustedIndex = shouldShowNoneOption ? newIndex : newIndex
                        if adjustedIndex < (filteredPersonas.count + (shouldShowNoneOption ? 1 : 0)) {
                            proxy.scrollTo("persona-\(adjustedIndex)", anchor: .center)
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

    private func personaRow(persona: Persona?, isSelected: Bool) -> some View {
        SelectorPersonaRowView(persona: persona, isSelected: isSelected)
    }

    private func getGlobalIndex(providerIndex: Int, modelIndex: Int) -> Int {
        var index = 0
        for i in 0..<providerIndex {
            index += filteredProviders[i].1.count
        }
        return index + modelIndex
    }

    private func updateSelectedIndex() {
        if selectorMode == .models {
            selectedIndex = findCurrentlySelectedModelIndex()
        } else {
            selectedIndex = findCurrentlySelectedPersonaIndex()
        }
    }

    private func moveSelection(_ direction: Int) {
        let totalItems = selectorMode == .models ? allFilteredModels.count : (filteredPersonas.count + (shouldShowNoneOption ? 1 : 0))
        guard totalItems > 0 else { return }

        selectedIndex = max(0, min(totalItems - 1, selectedIndex + direction))
    }

    private func selectCurrentItem() {
        if selectorMode == .models {
            selectCurrentModel()
        } else {
            selectCurrentPersona()
        }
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

    private func selectCurrentPersona() {
        if shouldShowNoneOption && selectedIndex == 0 {
            // Selected "None" option
            onPersonaSelected(nil)
        } else {
            let personaIndex = shouldShowNoneOption ? selectedIndex - 1 : selectedIndex
            if personaIndex >= 0 && personaIndex < filteredPersonas.count {
                let persona = filteredPersonas[personaIndex]
                onPersonaSelected(persona)
            }
        }

        // Focus the main app's input field after selection
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            NotificationCenter.default.post(name: NSNotification.Name("FocusTextInput"), object: nil)
        }
    }

        private func openSettings() {
        onDismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            let settingsTab = selectorMode == .models ? "Providers" : "Personas"
            NotificationCenter.default.post(
                name: NSNotification.Name("OpenSettings"),
                object: nil,
                userInfo: ["tab": settingsTab]
            )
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

struct SelectorPersonaRowView: View {
    let persona: Persona?
    let isSelected: Bool
    @State private var isHovered = false
    @EnvironmentObject private var personaManager: PersonaManager

    var body: some View {
        HStack {
            HStack(spacing: DesignSystem.Spacing.small.value) {
                if persona == nil {
                    Image(systemName: "person.slash")
                        .foregroundColor(DesignSystem.Colors.textSecondary)
                        .font(.system(size: DesignSystem.Size.iconMedium))
                }

                Text(persona?.name ?? "None")
                    .font(DesignSystem.Typography.body.value)
                    .foregroundColor(DesignSystem.Colors.textPrimary)
            }

            Spacer()

            if let persona = persona,
               let selectedPersona = personaManager.selectedPersona,
               persona.id == selectedPersona.id {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(.accentColor)
                    .font(.system(size: DesignSystem.Size.iconMedium))
            } else if persona == nil && personaManager.selectedPersona == nil {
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

struct SelectorTabButton: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(DesignSystem.Typography.body.value)
                .fontWeight(isSelected ? .semibold : .medium)
                .foregroundColor(textColor)
                .padding(.horizontal, DesignSystem.Spacing.medium.value)
                .padding(.vertical, DesignSystem.Spacing.small.value)
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.value)
                        .fill(backgroundFill)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.value)
                        .stroke(borderColor, lineWidth: 1.5)
                )
        }
        .buttonStyle(.plain)
        .contentShape(Rectangle())
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.15)) {
                isHovered = hovering
            }
        }
    }

    private var textColor: Color {
        if isSelected {
            return .accentColor
        } else if isHovered {
            return DesignSystem.Colors.textPrimary
        } else {
            return DesignSystem.Colors.textSecondary
        }
    }

    private var backgroundFill: Color {
        if isSelected {
            return Color.accentColor.opacity(0.1)
        } else if isHovered {
            return DesignSystem.Colors.background.opacity(0.8)
        } else {
            return Color.clear
        }
    }

    private var borderColor: Color {
        if isSelected {
            return Color.accentColor.opacity(0.6)
        } else if isHovered {
            return DesignSystem.Colors.border.opacity(0.3)
        } else {
            return Color.clear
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
