import SwiftUI

struct TextPreviewPopover: View {
    let capturedText: CapturedText
    @State private var copiedToClipboard = false
    @State private var copyButtonTimer: Timer?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header with app metadata
            HStack {
                // App icon and metadata
                HStack(spacing: DesignSystem.Spacing.small.rawValue) {
                    // Try to get app icon using bundle identifier first, then source app name
                    let appIcon: NSImage? = {
                        if let bundleIdentifier = capturedText.bundleIdentifier {
                            return NSWorkspace.shared.appIcon(forBundleIdentifier: bundleIdentifier)
                        } else {
                            return NSWorkspace.shared.appIcon(for: capturedText.sourceApp)
                        }
                    }()

                    if let appIcon = appIcon {
                        Image(nsImage: appIcon)
                            .resizable()
                            .frame(width: 24, height: 24)
                    } else {
                        Image(systemName: "doc.text")
                            .font(.system(size: 20))
                            .foregroundColor(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Text from \(capturedText.sourceApp)")
                            .font(.headline)

                        Text("Captured at \(capturedText.formattedTimestamp)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }

                Spacer()

                // Icon-only copy button
                Button(action: {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(capturedText.text, forType: .string)

                    // Show feedback and hide after delay
                    copiedToClipboard = true
                    copyButtonTimer?.invalidate()
                    copyButtonTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: false) { _ in
                        copiedToClipboard = false
                    }
                }) {
                    Image(systemName: copiedToClipboard ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 14))
                        .frame(width: 28, height: 28)
                        .foregroundColor(copiedToClipboard ? .green : .primary)
                        .background(
                            Circle()
                                .fill(Color(.textBackgroundColor).opacity(0.3))
                                .frame(width: 28, height: 28)
                        )
                }
                .buttonStyle(.plain)
            }

            Divider()

            // Text content in scrollable area
            ScrollView {
                Text(capturedText.text)
                    .font(.body)
                    .textSelection(.enabled)
                    .padding(.vertical, 4)
            }
        }
        .padding()
        .frame(minHeight: 200, maxHeight: 400)
        .onDisappear {
            copyButtonTimer?.invalidate()
        }
    }
}

#Preview {
    TextPreviewPopover(capturedText: CapturedText(
        text: "This is a sample of captured text that might be fairly long and require scrolling to view completely. It was captured from another application.",
        sourceApp: "Safari",
        bundleIdentifier: "com.apple.Safari",
        timestamp: Date()
    ))
}
