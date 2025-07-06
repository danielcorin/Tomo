import SwiftUI

struct SearchBar: View {
    @EnvironmentObject private var appState: AppState
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        HStack(spacing: DesignSystem.Spacing.small.rawValue) {
            // Search icon
            Image(systemName: "magnifyingglass")
                .foregroundColor(DesignSystem.Colors.textSecondary)
                .font(.system(size: DesignSystem.Size.iconSmall))

            // Search input
            TextField("Search messages...", text: $appState.searchService.searchQuery)
                .textFieldStyle(.plain)
                .focused($isSearchFocused)
                .onSubmit {
                    appState.searchService.navigateToNextMatch()
                }
                .onKeyPress(keys: [.return], action: { press in
                    if press.modifiers.contains(.shift) {
                        appState.searchService.navigateToPreviousMatch()
                        return .handled
                    }
                    return .ignored
                })
                .onChange(of: appState.searchService.searchQuery) { _, newValue in
                    appState.searchService.performSearch()
                }

                        // Match counter
            if !appState.searchService.searchMatches.isEmpty {
                let matchInfo = appState.searchService.getCurrentMatchInfo()
                Text("\(matchInfo.current)/\(matchInfo.total)")
                    .font(DesignSystem.Typography.caption)
                    .foregroundColor(DesignSystem.Colors.textSecondary)
                    .monospacedDigit()
            }

            // Clear button
            Button(action: {
                appState.searchService.clearSearch()
                isSearchFocused = true
            }) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: DesignSystem.Size.iconSmall))
                    .foregroundColor(DesignSystem.Colors.textSecondary)
            }
            .buttonStyle(.plain)
            .opacity(appState.searchService.searchQuery.isEmpty ? 0 : 1)

            // Navigation buttons
            HStack(spacing: DesignSystem.Spacing.xs.rawValue) {
                Button(action: {
                    appState.searchService.navigateToPreviousMatch()
                }) {
                    Image(systemName: "chevron.up")
                        .font(.system(size: DesignSystem.Size.iconSmall))
                }
                .buttonStyle(.plain)
                .disabled(appState.searchService.searchMatches.isEmpty)

                Button(action: {
                    appState.searchService.navigateToNextMatch()
                }) {
                    Image(systemName: "chevron.down")
                        .font(.system(size: DesignSystem.Size.iconSmall))
                }
                .buttonStyle(.plain)
                .disabled(appState.searchService.searchMatches.isEmpty)
            }

            // Close button
            Button(action: {
                appState.hideSearch()
            }) {
                Image(systemName: "xmark")
                    .font(.system(size: DesignSystem.Size.iconSmall))
                    .foregroundColor(DesignSystem.Colors.textSecondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, DesignSystem.Spacing.medium.rawValue)
        .padding(.vertical, DesignSystem.Spacing.small.rawValue)
        .background(
            RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.rawValue)
                .fill(Material.ultraThickMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.rawValue)
                .stroke(DesignSystem.Colors.border, lineWidth: 1)
        )
        .onAppear {
            isSearchFocused = true
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("FocusSearchInput"))) { _ in
            isSearchFocused = true
        }
        .onKeyPress(.escape) {
            if !appState.searchService.searchQuery.isEmpty {
                // If there's a search query, clear it first (like the clear button)
                appState.searchService.clearSearch()
                isSearchFocused = true
            } else {
                // If no search query, hide the search bar
                appState.hideSearch()
            }
            return .handled
        }
    }
}

#Preview {
    SearchBar()
        .environmentObject(AppState.shared)
        .padding()
}
