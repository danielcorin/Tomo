import SwiftUI
import Sparkle

struct UpdaterSettingsView: View {
    private let updater: SPUUpdater
    let contentPadding: CGFloat

    @State private var automaticallyChecksForUpdates: Bool
    @State private var automaticallyDownloadsUpdates: Bool

    init(updater: SPUUpdater, contentPadding: CGFloat) {
        self.updater = updater
        self.contentPadding = contentPadding
        self.automaticallyChecksForUpdates = updater.automaticallyChecksForUpdates
        self.automaticallyDownloadsUpdates = updater.automaticallyDownloadsUpdates
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.large.rawValue) {
            FormField(label: "Updates", systemImage: "arrow.clockwise") {
                SettingsToggleField(
                    title: "Automatically check for updates",
                    isOn: $automaticallyChecksForUpdates,
                    onChange: { newValue in
                        updater.automaticallyChecksForUpdates = newValue
                    }
                )

                SettingsToggleField(
                    title: "Automatically download updates",
                    isOn: $automaticallyDownloadsUpdates,
                    isDisabled: !automaticallyChecksForUpdates,
                    onChange: { newValue in
                        updater.automaticallyDownloadsUpdates = newValue
                    }
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Supporting Views

    struct SettingsToggleField: View {
        let title: String
        @Binding var isOn: Bool
        let isDisabled: Bool
        var onChange: ((Bool) -> Void)? = nil

        @State private var localIsOn: Bool

        init(title: String, isOn: Binding<Bool>, isDisabled: Bool = false, onChange: ((Bool) -> Void)? = nil) {
            self.title = title
            self._isOn = isOn
            self.isDisabled = isDisabled
            self.onChange = onChange
            self._localIsOn = State(initialValue: isOn.wrappedValue)
        }

        var body: some View {
            HStack {
                Toggle(title, isOn: $localIsOn)
                    .disabled(isDisabled)
                    .onChange(of: localIsOn) { oldVal, newVal in
                        isOn = newVal
                        onChange?(newVal)
                    }
                    .labelsHidden()
                    .toggleStyle(SwitchToggleStyle(tint: DesignSystem.Colors.accent))
                    .controlSize(.small)

                Text(title)
                    .font(DesignSystem.Typography.body)
                    .foregroundColor(isDisabled ? DesignSystem.Colors.textSecondary.opacity(0.5) : DesignSystem.Colors.textSecondary)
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
            .onChange(of: isOn) { oldVal, newVal in
                if localIsOn != newVal {
                    localIsOn = newVal
                }
            }
        }
    }
}
