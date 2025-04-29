import SwiftUI
import KeyboardShortcuts

struct HotkeysSettingsView: View {
    let contentPadding: CGFloat

    var body: some View {
        VStack(spacing: 20) {
            FormField(label: "Global Shortcuts", systemImage: "command") {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Configure system-wide keyboard shortcuts to control the app even when it's not in focus")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.bottom, 4)

                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 8) {
                            Text("Toggle App:")
                                .frame(width: 120, alignment: .leading)
                            KeyboardShortcuts.Recorder(for: .toggleApp)
                                .frame(maxWidth: .infinity)
                        }

                        HStack(spacing: 8) {
                            Text("Capture Text:")
                                .frame(width: 120, alignment: .leading)
                            KeyboardShortcuts.Recorder(for: .captureSelectedText)
                                .frame(maxWidth: .infinity)
                        }

                        HStack(spacing: 8) {
                            Text("Capture Window:")
                                .frame(width: 120, alignment: .leading)
                            KeyboardShortcuts.Recorder(for: .captureWindow)
                                .frame(maxWidth: .infinity)
                        }

                        HStack(spacing: 8) {
                            Text("Capture Area:")
                                .frame(width: 120, alignment: .leading)
                            KeyboardShortcuts.Recorder(for: .captureInteractive)
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .padding(.vertical, 8)

                    Text("Changes to keyboard shortcuts are applied immediately")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 4)
                }
                .padding(12)
                .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.gray.opacity(0.2), lineWidth: 1)
                )
            }
        }
        .padding(.horizontal, contentPadding)
        .frame(maxWidth: .infinity)
    }
}
