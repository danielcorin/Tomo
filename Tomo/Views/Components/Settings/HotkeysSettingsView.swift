import SwiftUI
import KeyboardShortcuts

struct HotkeysSettingsView: View {
    let contentPadding: CGFloat

    var body: some View {
        ScrollView {
            VStack(spacing: DesignSystem.Spacing.xl.rawValue) {
                FormField(label: "Global Shortcuts", systemImage: "command") {
                    VStack(alignment: .leading, spacing: DesignSystem.Spacing.medium.rawValue) {
                        Text("Configure system-wide keyboard shortcuts to control the app even when it's not in focus")
                            .font(DesignSystem.Typography.caption)
                            .foregroundStyle(DesignSystem.Colors.textSecondary)
                            .padding(.bottom, DesignSystem.Spacing.xs.rawValue)

                        VStack(alignment: .leading, spacing: DesignSystem.Spacing.medium.rawValue) {
                            ShortcutRow(label: "Toggle App:", shortcutName: .toggleApp)
                            ShortcutRow(label: "Capture Text:", shortcutName: .captureSelectedText)
                            ShortcutRow(label: "Capture Window:", shortcutName: .captureWindow)
                            ShortcutRow(label: "Capture Area:", shortcutName: .captureInteractive)
                            ShortcutRow(label: "Capture Full Screen:", shortcutName: .captureFullScreen)
                        }
                        .padding(.vertical, DesignSystem.Spacing.base.rawValue)

                        Text("Changes to keyboard shortcuts are applied immediately")
                            .font(DesignSystem.Typography.caption)
                            .foregroundStyle(DesignSystem.Colors.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.top, DesignSystem.Spacing.xs.rawValue)
                    }
                    .padding(DesignSystem.Spacing.medium.rawValue)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .conditionalMaterial(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: DesignSystem.Radius.large.rawValue))
                    .overlay(
                        RoundedRectangle(cornerRadius: DesignSystem.Radius.large.rawValue)
                            .stroke(Color.gray.opacity(DesignSystem.Opacity.light), lineWidth: DesignSystem.Layout.defaultStrokeWidth)
                    )
                }

                FormField(label: "Window Positioning", systemImage: "rectangle.on.rectangle") {
                    VStack(alignment: .leading, spacing: DesignSystem.Spacing.medium.rawValue) {
                        Text("Move the Tomo window to different positions on the current screen")
                            .font(DesignSystem.Typography.caption)
                            .foregroundStyle(DesignSystem.Colors.textSecondary)
                            .padding(.bottom, DesignSystem.Spacing.xs.rawValue)

                        VStack(alignment: .leading, spacing: DesignSystem.Spacing.medium.rawValue) {
                            ShortcutRow(label: "Move Window Left:", shortcutName: .moveWindowLeft)
                            ShortcutRow(label: "Move Window Right:", shortcutName: .moveWindowRight)
                            ShortcutRow(label: "Move Window Top:", shortcutName: .moveWindowTop)
                            ShortcutRow(label: "Move Window Bottom:", shortcutName: .moveWindowBottom)
                        }
                        .padding(.vertical, DesignSystem.Spacing.base.rawValue)

                        Text("Window positioning shortcuts work when the app is active")
                            .font(DesignSystem.Typography.caption)
                            .foregroundStyle(DesignSystem.Colors.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.top, DesignSystem.Spacing.xs.rawValue)
                    }
                    .padding(DesignSystem.Spacing.medium.rawValue)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .conditionalMaterial(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: DesignSystem.Radius.large.rawValue))
                    .overlay(
                        RoundedRectangle(cornerRadius: DesignSystem.Radius.large.rawValue)
                            .stroke(Color.gray.opacity(DesignSystem.Opacity.light), lineWidth: DesignSystem.Layout.defaultStrokeWidth)
                    )
                }
            }
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Supporting Views

struct ShortcutRow: View {
    let label: String
    let shortcutName: KeyboardShortcuts.Name

    var body: some View {
        HStack {
            Text(label)
                .font(DesignSystem.Typography.body)
                .lineLimit(1)

            Spacer()

            KeyboardShortcuts.Recorder(for: shortcutName)
        }
        .padding(.horizontal, DesignSystem.Spacing.base.rawValue)
        .frame(maxWidth: .infinity)
    }
}
