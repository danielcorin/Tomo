import SwiftUI

struct SelectorSearchField: View {
    @Binding var searchText: String
    let selectorMode: SelectorMode
    @Binding var isSearchFocused: Bool
    @Binding var isClearButtonHovered: Bool
    @Binding var isSettingsButtonHovered: Bool
    let onSubmit: () -> Void
    let onSettingsPressed: () -> Void
    @FocusState private var internalFocusState: Bool

    var body: some View {
        HStack(spacing: DesignSystem.Spacing.medium.value) {
            HStack(spacing: DesignSystem.Spacing.small.value) {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(DesignSystem.Colors.textSecondary)
                    .font(.system(size: DesignSystem.Size.iconMedium))

                TextField(placeholder, text: $searchText)
                    .textFieldStyle(.plain)
                    .focused($internalFocusState)
                    .font(DesignSystem.Typography.body.value)
                    .foregroundColor(DesignSystem.Colors.textPrimary)
                    .onSubmit(onSubmit)
                    .onAppear {
                        // Sync focus state on appear and ensure focus if needed
                        DispatchQueue.main.async {
                            internalFocusState = isSearchFocused
                        }
                    }
                    .onChange(of: isSearchFocused) { _, newValue in
                        // Use main async queue to ensure focus change happens after view updates
                        DispatchQueue.main.async {
                            internalFocusState = newValue
                        }
                    }
                    .onChange(of: internalFocusState) { _, newValue in
                        isSearchFocused = newValue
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

            Button(action: onSettingsPressed) {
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

    private var placeholder: String {
        selectorMode == .models ? "Search models and providers..." : "Search personas..."
    }
}

#Preview {
    struct PreviewWrapper: View {
        @State private var searchText = ""
        @State private var isClearButtonHovered = false
        @State private var isSettingsButtonHovered = false
        @State private var isSearchFocused = true

        var body: some View {
            SelectorSearchField(
                searchText: $searchText,
                selectorMode: .models,
                isSearchFocused: $isSearchFocused,
                isClearButtonHovered: $isClearButtonHovered,
                isSettingsButtonHovered: $isSettingsButtonHovered,
                onSubmit: {},
                onSettingsPressed: {}
            )
        }
    }

    return PreviewWrapper()
}
