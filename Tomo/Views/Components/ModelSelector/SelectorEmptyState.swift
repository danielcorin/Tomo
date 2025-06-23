import SwiftUI

struct SelectorEmptyState: View {
    let selectorMode: SelectorMode
    let searchText: String

    var body: some View {
        VStack(spacing: DesignSystem.Spacing.medium.value) {
            Image(systemName: iconName)
                .font(.system(size: DesignSystem.Size.iconXLarge))
                .foregroundColor(DesignSystem.Colors.textSecondary)

            Text(primaryMessage)
                .font(DesignSystem.Typography.headline.value)
                .foregroundColor(DesignSystem.Colors.textSecondary)

            Text(secondaryMessage)
                .font(DesignSystem.Typography.body.value)
                .foregroundColor(DesignSystem.Colors.textSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var iconName: String {
        selectorMode == .models ? "magnifyingglass" : "person.crop.circle"
    }

    private var primaryMessage: String {
        selectorMode == .models ? "No models found" : "No personas found"
    }

    private var secondaryMessage: String {
        if selectorMode == .models {
            return "Try adjusting your search terms"
        } else {
            return searchText.isEmpty ? "Create personas in Settings" : "Try adjusting your search terms"
        }
    }
}

#Preview {
    Group {
        SelectorEmptyState(selectorMode: .models, searchText: "test")
        SelectorEmptyState(selectorMode: .personas, searchText: "")
        SelectorEmptyState(selectorMode: .personas, searchText: "test")
    }
}
