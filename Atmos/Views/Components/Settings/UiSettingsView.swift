import SwiftUI

struct UiSettingsView: View {
    @Binding var hideInputButtons: Bool
    let contentPadding: CGFloat

    var body: some View {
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
        }
        .padding(.horizontal, contentPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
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
            self._isOn = isOn
            self.onChange = onChange
            // Initialize the local state with the binding's current value
            self._localIsOn = State(initialValue: isOn.wrappedValue)
        }

        var body: some View {
            VStack(alignment: .leading, spacing: DesignSystem.Spacing.medium.rawValue) {
                Toggle(title, isOn: $localIsOn)
                    .onChange(of: localIsOn) { _, newValue in
                        // Update the binding and trigger the onChange callback
                        isOn = newValue
                        onChange?(newValue)
                    }
                    .padding(.vertical, DesignSystem.Spacing.base.rawValue)
            }
            .padding(DesignSystem.Spacing.medium.rawValue)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: DesignSystem.Radius.large.rawValue))
            .overlay(
                RoundedRectangle(cornerRadius: DesignSystem.Radius.large.rawValue)
                    .stroke(Color.gray.opacity(DesignSystem.Opacity.light), lineWidth: DesignSystem.Layout.defaultStrokeWidth)
            )
            // Ensure our local state stays in sync if isOn changes from outside
            .onChange(of: isOn) { _, newValue in
                if localIsOn != newValue {
                    localIsOn = newValue
                }
            }
        }
    }
}
