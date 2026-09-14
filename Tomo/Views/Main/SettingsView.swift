import KeyboardShortcuts
import Sparkle
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var appState: AppState
    @StateObject private var personaManager = PersonaManager.shared
    @State private var showAlert = false
    @State private var alertMessage = ""
    @AppStorage("hideInputButtons") private var hideInputButtons = false
    @AppStorage(AppConfig.hideTrafficLightButtonsKey) private var hideTrafficLightButtons = false
    @AppStorage(AppConfig.enableWindowHoverKey) private var enableWindowHover = false
    @AppStorage(AppConfig.hideMenuBarIconKey) private var hideMenuBarIcon = false
    @AppStorage(AppConfig.hideDockIconKey) private var hideDockIcon = false
    @AppStorage(AppConfig.launchAtLoginKey) private var launchAtLogin = false
    @AppStorage(AppConfig.disableFrostedGlassKey) private var disableFrostedGlass = false
    @AppStorage(AppConfig.followBetweenSpacesKey) private var followBetweenSpaces = false
    @AppStorage(AppConfig.highlightThemeKey) private var highlightTheme = AppConfig.defaultHighlightTheme
    @State private var selectedTab: String = "Providers"
    @Environment(\.colorScheme) private var colorScheme

    private let updater: SPUUpdater

    init(updater: SPUUpdater) {
        self.updater = updater
    }

    var body: some View {
        VStack {
            TabView(selection: $selectedTab) {
                ProviderConfigurationView(
                    contentPadding: SheetDimensions.contentPadding
                )
                .tabItem {
                    Label("Providers", systemImage: "server.rack")
                }
                .tag("Providers")

                LocalAPISettingsView(
                    contentPadding: SheetDimensions.contentPadding
                )
                .tabItem {
                    Label("API", systemImage: "network")
                }
                .tag("API")

                UiSettingsView(
                    hideInputButtons: $hideInputButtons,
                    hideTrafficLightButtons: $hideTrafficLightButtons,
                    enableWindowHover: $enableWindowHover,
                    hideMenuBarIcon: $hideMenuBarIcon,
                    hideDockIcon: $hideDockIcon,
                    launchAtLogin: $launchAtLogin,
                    disableFrostedGlass: $disableFrostedGlass,
                    followBetweenSpaces: $followBetweenSpaces,
                    highlightTheme: $highlightTheme,
                    contentPadding: SheetDimensions.contentPadding
                )
                .tabItem {
                    Label("UI", systemImage: "slider.horizontal.3")
                }
                .tag("UI")

                SystemPromptSettingsView(
                    contentPadding: SheetDimensions.contentPadding
                )
                .environmentObject(personaManager)
                .tabItem {
                    Label("Personas", systemImage: "person.crop.circle")
                }
                .tag("Personas")

                HotkeysSettingsView(
                    contentPadding: SheetDimensions.contentPadding
                )
                .tabItem {
                    Label("Hotkeys", systemImage: "keyboard")
                }
                .tag("Hotkeys")

                AccessibilitySettingsView(
                    contentPadding: SheetDimensions.contentPadding,
                    isTabSelected: .constant(true)
                )
                .tabItem {
                    Label("Text Capture", systemImage: "text.viewfinder")
                }
                .tag("Accessibility")

                UpdaterSettingsView(
                    updater: updater,
                    contentPadding: SheetDimensions.contentPadding
                )
                .tabItem {
                    Label("Updates", systemImage: "arrow.clockwise")
                }
                .tag("Updates")

            }

            Spacer()
        }
        .padding()
        .frame(
            minWidth: 380,
            idealWidth: 400,
            maxWidth: 450,
            minHeight: 450,
            maxHeight: .infinity
        )
        .background(Color(.windowBackgroundColor))
        .onAppear {
            // Always prioritize the desired tab (handles "Open Provider Settings" case)
            selectedTab = normalizedSettingsTab(appState.desiredSettingsTab)
            if appState.desiredSettingsTab != selectedTab {
                appState.desiredSettingsTab = selectedTab
            }
        }
        .onDisappear {
            // Save the selected tab to UserDefaults for persistence
            UserDefaults.standard.set(selectedTab, forKey: AppConfig.lastSelectedSettingsTabKey)
        }
        .onChange(of: selectedTab) { _, newTab in
            // Save immediately when tab changes
            UserDefaults.standard.set(newTab, forKey: AppConfig.lastSelectedSettingsTabKey)
            // Update desired tab to match current selection for next time settings open
            if appState.desiredSettingsTab != newTab {
                appState.desiredSettingsTab = newTab
            }
        }
        .onChange(of: appState.desiredSettingsTab) { _, newTab in
            selectedTab = normalizedSettingsTab(newTab)
        }
        .alert(alertMessage, isPresented: $showAlert) {
            Button("OK", role: .cancel) {}
        }
    }

    private func normalizedSettingsTab(_ tab: String) -> String {
        let validTabs = [
            "Providers", "API", "UI", "Personas", "Hotkeys",
            "Accessibility", "Updates",
        ]
        return validTabs.first {
            $0.caseInsensitiveCompare(tab) == .orderedSame
        } ?? "Providers"
    }
}
