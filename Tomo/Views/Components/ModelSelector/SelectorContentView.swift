import SwiftUI

struct SelectorContentView: View {
    let selectorMode: SelectorMode
    let filteredProviders: [(Provider, [String])]
    let filteredPersonas: [Persona]
    let shouldShowNoneOption: Bool
    let animationDirection: ModelSelector.AnimationDirection
    let searchText: String
    @Binding var selectedIndex: Int
    let onModelSelected: (Provider, String) -> Void
    let onPersonaSelected: (Persona?) -> Void

    @EnvironmentObject private var personaManager: PersonaManager

    var body: some View {
        if isEmpty {
            SelectorEmptyState(selectorMode: selectorMode, searchText: searchText)
        } else {
            ZStack {
                if selectorMode == .models {
                    SelectorModelsList(
                        filteredProviders: filteredProviders,
                        selectedIndex: $selectedIndex,
                        onModelSelected: onModelSelected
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
                        onPersonaSelected: onPersonaSelected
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

    private var isEmpty: Bool {
        (selectorMode == .models && filteredProviders.isEmpty) ||
            (selectorMode == .personas && filteredPersonas.isEmpty && !shouldShowNoneOption && !personaManager.personas.isEmpty)
    }
}
