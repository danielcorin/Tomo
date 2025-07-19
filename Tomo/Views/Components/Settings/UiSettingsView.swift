import SwiftUI

struct UiSettingsView: View {
    @Binding var hideInputButtons: Bool
    @Binding var hideTrafficLightButtons: Bool
    @Binding var enableWindowHover: Bool
    @Binding var hideMenuBarIcon: Bool
    @Binding var hideDockIcon: Bool
    @Binding var launchAtLogin: Bool
    @Binding var disableFrostedGlass: Bool
    @Binding var followBetweenSpaces: Bool
    let contentPadding: CGFloat

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignSystem.Spacing.large.rawValue) {
                // Input area settings
                FormField(label: "Chat Input", systemImage: "bubble.left.and.text.bubble.right") {
                    SettingsToggleField(
                        title: "Hide input buttons (full-width text editor)",
                        isOn: $hideInputButtons,
                        onChange: { newValue in
                            // Update UserDefaults immediately
                            UserDefaults.standard.set(newValue, forKey: "hideInputButtons")
                            // Post notification for immediate UI update
                            NotificationCenter.default.post(name: NSNotification.Name("InputSettingsChanged"), object: nil)
                        }
                    )
                }

                // Window settings
                FormField(label: "Window", systemImage: "macwindow") {
                    SettingsToggleField(
                        title: "Hide traffic light buttons",
                        isOn: $hideTrafficLightButtons,
                        onChange: { newValue in
                            // Update UserDefaults immediately
                            UserDefaults.standard.set(newValue, forKey: AppConfig.hideTrafficLightButtonsKey)
                            // Post notification for immediate UI update
                            NotificationCenter.default.post(name: NSNotification.Name("WindowSettingsChanged"), object: nil)
                        }
                    )
                    SettingsToggleField(
                        title: "Enable window hover",
                        isOn: $enableWindowHover,
                        onChange: { newValue in
                            // Update UserDefaults immediately
                            UserDefaults.standard.set(newValue, forKey: AppConfig.enableWindowHoverKey)
                            // Post notification for immediate UI update
                            NotificationCenter.default.post(name: NSNotification.Name("WindowSettingsChanged"), object: nil)
                        }
                    )
                    SettingsToggleField(
                        title: "Enable window transparency",
                        isOn: Binding(
                            get: { !disableFrostedGlass },
                            set: { newValue in
                                disableFrostedGlass = !newValue
                                // Update UserDefaults immediately
                                UserDefaults.standard.set(!newValue, forKey: AppConfig.disableFrostedGlassKey)
                                // Post notification for immediate UI update
                                NotificationCenter.default.post(name: NSNotification.Name("OpacitySettingsChanged"), object: nil)
                            }
                        )
                    )
                    SettingsToggleField(
                        title: "Follow between spaces",
                        isOn: $followBetweenSpaces,
                        onChange: { newValue in
                            // Update UserDefaults immediately
                            UserDefaults.standard.set(newValue, forKey: AppConfig.followBetweenSpacesKey)
                            // Post notification for immediate UI update
                            NotificationCenter.default.post(name: NSNotification.Name("WindowSettingsChanged"), object: nil)
                        }
                    )
                }

                // App settings
                FormField(label: "App", systemImage: "app.badge") {
                    SettingsToggleField(
                        title: "Launch at login",
                        isOn: $launchAtLogin,
                        onChange: { newValue in
                            LaunchAtLoginManager.shared.isEnabled = newValue
                        }
                    )
                    SettingsToggleField(
                        title: "Hide menu bar icon",
                        isOn: $hideMenuBarIcon,
                        onChange: { newValue in
                            // Update UserDefaults immediately
                            UserDefaults.standard.set(newValue, forKey: AppConfig.hideMenuBarIconKey)
                            // Post notification for immediate UI update
                            NotificationCenter.default.post(name: NSNotification.Name("MenuBarSettingsChanged"), object: nil)
                        }
                    )
                    SettingsToggleField(
                        title: "Hide dock icon (settings will reopen)",
                        isOn: $hideDockIcon,
                        onChange: { newValue in
                            // Update UserDefaults immediately
                            UserDefaults.standard.set(newValue, forKey: AppConfig.hideDockIconKey)
                            // Post notification for immediate UI update
                            NotificationCenter.default.post(name: NSNotification.Name("DockSettingsChanged"), object: nil)
                        }
                    )
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - Supporting Views

    struct SettingsToggleField: View {
        let title: String
        @Binding var isOn: Bool
        var onChange: ((Bool) -> Void)? = nil

        // Use a local state that is initialized from the binding
        @State private var localIsOn: Bool

        init(title: String, isOn: Binding<Bool>, onChange: ((Bool) -> Void)? = nil) {
            self.title = title
            _isOn = isOn
            self.onChange = onChange
            // Initialize the local state with the binding's current value
            _localIsOn = State(initialValue: isOn.wrappedValue)
        }

        var body: some View {
            HStack {
                Toggle(title, isOn: $localIsOn)
                    .onChange(of: localIsOn) { _, newVal in
                        isOn = newVal // Update the binding
                        onChange?(newVal) // Call the onChange handler if provided
                    }
                    .labelsHidden()
                    .toggleStyle(SwitchToggleStyle(tint: DesignSystem.Colors.accent))
                    .controlSize(.small)

                Text(title)
                    .font(DesignSystem.Typography.body)
                    .foregroundColor(DesignSystem.Colors.textSecondary)
                    .padding(.leading, DesignSystem.Spacing.tiny.rawValue)

                Spacer()
            }
            .padding(DesignSystem.Spacing.medium.rawValue)
            .frame(maxWidth: .infinity, alignment: .leading)
            .conditionalMaterial(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: DesignSystem.Radius.large.rawValue))
            .overlay(
                RoundedRectangle(cornerRadius: DesignSystem.Radius.large.rawValue)
                    .stroke(Color.gray.opacity(DesignSystem.Opacity.light), lineWidth: DesignSystem.Layout.defaultStrokeWidth)
            )
            .onChange(of: isOn) { _, newVal in
                if localIsOn != newVal {
                    localIsOn = newVal
                }
            }
        }
    }
}
