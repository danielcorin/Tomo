import SwiftUI

struct UiSettingsView: View {
    @Binding var hideInputButtons: Bool
    @State private var toggleState: Bool
    let contentPadding: CGFloat

    init(hideInputButtons: Binding<Bool>, contentPadding: CGFloat) {
        self._hideInputButtons = hideInputButtons
        self._toggleState = State(initialValue: hideInputButtons.wrappedValue)
        self.contentPadding = contentPadding
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.large.rawValue) {
            // Input area settings
            FormField(label: "Chat Input", systemImage: "bubble.left.and.text.bubble.right") {
                SettingsToggleField(
                    title: "Hide input buttons (full-width text editor)",
                    isOn: $toggleState,
                    onChange: { newValue in
                        hideInputButtons = newValue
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
}

// MARK: - Supporting Views

struct SettingsToggleField: View {
    let title: String
    @Binding var isOn: Bool
    var onChange: ((Bool) -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.medium.rawValue) {
            Toggle(title, isOn: $isOn)
                .onChange(of: isOn) { oldValue, newValue in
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
    }
}
