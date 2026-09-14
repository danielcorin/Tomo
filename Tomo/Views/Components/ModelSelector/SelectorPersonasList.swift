import SwiftUI

struct SelectorPersonasList: View {
    let filteredPersonas: [Persona]
    let shouldShowNoneOption: Bool
    @Binding var selectedIndex: Int
    let onPersonaSelected: (Persona?) -> Void
    @EnvironmentObject private var personaManager: PersonaManager

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: DesignSystem.Spacing.small.value) {
                    // Show "Create personas in Settings" option when no personas exist
                    if personaManager.personas.isEmpty && filteredPersonas.isEmpty {
                        SelectorPersonaRow(
                            persona: nil,
                            isSelected: selectedIndex == 0,
                            isCreateOption: true
                        )
                        .id("persona-create")
                        .onTapGesture {
                            selectedIndex = 0
                            // Defer settings opening to avoid state update conflicts
                            DispatchQueue.main.async {
                                // Open settings to personas tab
                                NotificationCenter.default.post(
                                    name: .openSettings,
                                    object: nil,
                                    userInfo: ["tab": "Personas"]
                                )
                                // Dismiss the selector
                                NotificationCenter.default.post(name: .dismissModelSelector, object: nil)
                            }
                        }
                    } else {
                        // Show regular options when personas exist
                        if shouldShowNoneOption {
                            SelectorPersonaRow(
                                persona: nil,
                                isSelected: selectedIndex == 0
                            )
                            .id("persona-none")
                            .onTapGesture {
                                selectedIndex = 0
                                onPersonaSelected(nil)
                            }
                        }

                        ForEach(Array(filteredPersonas.enumerated()), id: \.offset) { index, persona in
                            let adjustedIndex = shouldShowNoneOption ? index + 1 : index
                            SelectorPersonaRow(
                                persona: persona,
                                isSelected: adjustedIndex == selectedIndex
                            )
                            .id("persona-\(adjustedIndex)")
                            .onTapGesture {
                                selectedIndex = adjustedIndex
                                onPersonaSelected(persona)
                            }
                        }
                    }
                }
                .padding(.horizontal, DesignSystem.Spacing.medium.value)
                .padding(.bottom, DesignSystem.Spacing.medium.value)
                .padding(.top, DesignSystem.Spacing.small.value)
            }
            .scrollIndicators(.hidden)
            .onAppear {
                scrollToCurrentSelection(proxy: proxy)
            }
            .onChange(of: selectedIndex) { _, newIndex in
                if shouldShowNoneOption && newIndex == 0 {
                    proxy.scrollTo("persona-none", anchor: UnitPoint.center)
                } else {
                    let adjustedIndex = shouldShowNoneOption ? newIndex : newIndex
                    if adjustedIndex < (filteredPersonas.count + (shouldShowNoneOption ? 1 : 0)) {
                        proxy.scrollTo("persona-\(adjustedIndex)", anchor: UnitPoint.center)
                    }
                }
            }
        }
    }

    private func scrollToCurrentSelection(proxy: ScrollViewProxy) {
        let currentIndex = personaManager.findSelectedPersonaIndex(in: filteredPersonas, shouldShowNoneOption: shouldShowNoneOption)
        guard currentIndex >= 0 else { return }
        // Scroll before the first frame is shown; a delayed scroll here reads
        // as the list visibly jumping right after the selector opens. The
        // async retry covers layout not being complete during onAppear.
        proxy.scrollTo("persona-\(currentIndex)", anchor: UnitPoint.center)
        DispatchQueue.main.async {
            proxy.scrollTo("persona-\(currentIndex)", anchor: UnitPoint.center)
        }
    }
}

struct SelectorPersonaRow: View {
    let persona: Persona?
    let isSelected: Bool
    let isCreateOption: Bool
    @State private var isHovered = false
    @EnvironmentObject private var personaManager: PersonaManager

    init(persona: Persona?, isSelected: Bool, isCreateOption: Bool = false) {
        self.persona = persona
        self.isSelected = isSelected
        self.isCreateOption = isCreateOption
    }

    var body: some View {
        HStack {
            HStack(spacing: DesignSystem.Spacing.small.value) {
                if isCreateOption {
                    Image(systemName: "plus.circle")
                        .foregroundColor(DesignSystem.Colors.textSecondary)
                        .font(.system(size: DesignSystem.Size.iconMedium))
                } else if persona == nil {
                    Image(systemName: "person.slash")
                        .foregroundColor(DesignSystem.Colors.textSecondary)
                        .font(.system(size: DesignSystem.Size.iconMedium))
                }

                Text(displayText)
                    .font(DesignSystem.Typography.body.value)
                    .foregroundColor(textColor)
            }

            Spacer()

            if !isCreateOption {
                if let persona = persona,
                   let selectedPersona = personaManager.selectedPersona,
                   persona.id == selectedPersona.id
                {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.accentColor)
                        .font(.system(size: DesignSystem.Size.iconMedium))
                } else if persona == nil && personaManager.selectedPersona == nil {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.accentColor)
                        .font(.system(size: DesignSystem.Size.iconMedium))
                }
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
                .stroke(borderColor, lineWidth: DesignSystem.Layout.defaultStrokeWidth)
        )
        .contentShape(Rectangle())
        .onHover { hovering in
            withAnimation(.easeInOut(duration: DesignSystem.Duration.hover.value)) {
                isHovered = hovering
            }
        }
    }

    private var displayText: String {
        if isCreateOption {
            return "Create personas in Settings"
        } else {
            return persona?.name ?? "None"
        }
    }

    private var textColor: Color {
        return DesignSystem.Colors.textPrimary
    }

    private var backgroundFill: Color {
        if isSelected {
            return Color.accentColor.opacity(DesignSystem.Opacity.light)
        } else if isHovered {
            return Color.accentColor.opacity(DesignSystem.Opacity.ultraLight)
        } else {
            return Color.clear
        }
    }

    private var borderColor: Color {
        if isSelected {
            return Color.accentColor
        } else if isHovered {
            return Color.accentColor.opacity(DesignSystem.Opacity.medium)
        } else {
            return Color.clear
        }
    }
}

#Preview {
    SelectorPersonasList(
        filteredPersonas: [],
        shouldShowNoneOption: true,
        selectedIndex: .constant(0),
        onPersonaSelected: { _ in }
    )
    .environmentObject(PersonaManager.shared)
    .environmentObject(AppState.shared)
}
