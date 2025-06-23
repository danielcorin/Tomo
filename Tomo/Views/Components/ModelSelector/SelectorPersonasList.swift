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
                .padding(.horizontal, DesignSystem.Spacing.medium.value)
                .padding(.bottom, DesignSystem.Spacing.medium.value)
                .padding(.top, DesignSystem.Spacing.small.value)
            }
            .scrollIndicators(.hidden)
            .onAppear {
                scrollToCurrentSelection(proxy: proxy)
            }
            .onChange(of: selectedIndex) { _, newIndex in
                withAnimation(.easeInOut(duration: DesignSystem.Duration.hover.value)) {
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
    }

    private func scrollToCurrentSelection(proxy: ScrollViewProxy) {
        let currentIndex = findCurrentlySelectedPersonaIndex()
        if currentIndex >= 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + DesignSystem.Duration.hover.value) {
                withAnimation(.easeInOut(duration: DesignSystem.Duration.standard.value)) {
                    proxy.scrollTo("persona-\(currentIndex)", anchor: UnitPoint.center)
                }
            }
        }
    }

    private func findCurrentlySelectedPersonaIndex() -> Int {
        guard let selectedPersona = personaManager.selectedPersona else {
            return shouldShowNoneOption ? 0 : -1
        }

        for (index, persona) in filteredPersonas.enumerated() {
            if persona.id == selectedPersona.id {
                return shouldShowNoneOption ? index + 1 : index
            }
        }
        return shouldShowNoneOption ? 0 : -1
    }
}

struct SelectorPersonaRow: View {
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
                .stroke(borderColor, lineWidth: DesignSystem.Layout.defaultStrokeWidth)
        )
        .contentShape(Rectangle())
        .onHover { hovering in
            withAnimation(.easeInOut(duration: DesignSystem.Duration.hover.value)) {
                isHovered = hovering
            }
        }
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
}
