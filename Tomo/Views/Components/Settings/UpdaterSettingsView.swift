import Sparkle
import SwiftUI

struct UpdaterSettingsView: View {
    private let updater: SPUUpdater
    let contentPadding: CGFloat

    @State private var automaticallyChecksForUpdates: Bool
    @State private var automaticallyDownloadsUpdates: Bool
    @State private var canCheckForUpdates: Bool
    @ObservedObject private var updateChannels = UpdateChannelSettings.shared

    init(updater: SPUUpdater, contentPadding: CGFloat) {
        self.updater = updater
        self.contentPadding = contentPadding
        automaticallyChecksForUpdates = updater.automaticallyChecksForUpdates
        automaticallyDownloadsUpdates = updater.automaticallyDownloadsUpdates
        canCheckForUpdates = updater.canCheckForUpdates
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

                Toggle("Include beta updates", isOn: $updateChannels.includeBetaUpdates)
                    .toggleStyle(.checkbox)
                    .font(DesignSystem.Typography.body)
                    .foregroundStyle(DesignSystem.Colors.textSecondary)
                    .disabled(!canCheckForUpdates)
                    .onChange(of: updateChannels.includeBetaUpdates) { _, _ in
                        updater.resetUpdateCycle()
                    }
                    .padding(DesignSystem.Spacing.medium.rawValue)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .conditionalMaterial(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: DesignSystem.Radius.large.rawValue))
                    .overlay(
                        RoundedRectangle(cornerRadius: DesignSystem.Radius.large.rawValue)
                            .stroke(DesignSystem.Colors.border, lineWidth: DesignSystem.Layout.defaultStrokeWidth)
                    )

                Text("Turning this off keeps your current version until a newer stable release is available.")
                    .font(DesignSystem.Typography.caption.value)
                    .foregroundStyle(DesignSystem.Colors.textSecondary)

                CheckForUpdatesButton(
                    updater: updater,
                    canCheckForUpdates: canCheckForUpdates
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onReceive(updater.publisher(for: \.canCheckForUpdates)) { newValue in
            canCheckForUpdates = newValue
        }
    }

    // MARK: - Supporting Views

    struct CheckForUpdatesButton: View {
        let updater: SPUUpdater
        let canCheckForUpdates: Bool

        var body: some View {
            HStack {
                Spacer()

                Button("Check for Updates") {
                    updater.checkForUpdates()
                }
                .disabled(!canCheckForUpdates)
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)

                Spacer()
            }
            .padding(DesignSystem.Spacing.medium.rawValue)
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }

    struct SettingsToggleField: View {
        let title: String
        @Binding var isOn: Bool
        let isDisabled: Bool
        var onChange: ((Bool) -> Void)?

        @State private var localIsOn: Bool

        init(title: String, isOn: Binding<Bool>, isDisabled: Bool = false, onChange: ((Bool) -> Void)? = nil) {
            self.title = title
            _isOn = isOn
            self.isDisabled = isDisabled
            self.onChange = onChange
            _localIsOn = State(initialValue: isOn.wrappedValue)
        }

        var body: some View {
            HStack {
                Toggle(title, isOn: $localIsOn)
                    .disabled(isDisabled)
                    .onChange(of: localIsOn) { _, newVal in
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
                    .stroke(DesignSystem.Colors.border, lineWidth: DesignSystem.Layout.defaultStrokeWidth)
            )
            .onChange(of: isOn) { _, newVal in
                if localIsOn != newVal {
                    localIsOn = newVal
                }
            }
        }
    }
}
