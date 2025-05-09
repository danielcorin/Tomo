import SwiftUI

struct AccessibilitySettingsView: View {
    let contentPadding: CGFloat
    @Binding var isTabSelected: Bool
    @State private var isAccessibilityGranted = false
    @State private var permissionCheckTimer: Timer? = nil

    init(contentPadding: CGFloat, isTabSelected: Binding<Bool> = .constant(true)) {
        self.contentPadding = contentPadding
        self._isTabSelected = isTabSelected
    }

    var body: some View {
        VStack(spacing: DesignSystem.Spacing.large.rawValue) {
            FormField(label: "Accessibility Permission", systemImage: "hand.raised.fill") {
                VStack(spacing: DesignSystem.Spacing.medium.rawValue) {
                    HStack(spacing: DesignSystem.Spacing.small.rawValue) {
                        SystemImage(
                            isAccessibilityGranted ? "checkmark.circle.fill" : "exclamationmark.circle.fill",
                            size: DesignSystem.Size.iconMedium,
                            color: isAccessibilityGranted ? .green : .orange
                        )

                        Text(isAccessibilityGranted ? "Permission Granted" : "Permission Required")
                            .font(DesignSystem.Typography.body)
                            .foregroundStyle(isAccessibilityGranted ? Color.green : Color.primary)

                        Spacer()
                    }

                    if !isAccessibilityGranted {
                        Text("Atmos needs accessibility permission to capture text from other applications.")
                            .font(DesignSystem.Typography.caption)
                            .foregroundStyle(DesignSystem.Colors.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, DesignSystem.Spacing.small.rawValue)
                    }
                        Button(action: openAccessibilitySettings) {
                            Text("Open System Settings")
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, DesignSystem.Spacing.tiny.rawValue)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.regular)
                        .padding(.top, DesignSystem.Spacing.small.rawValue)
                }
                .padding(DesignSystem.Spacing.medium.rawValue)
                .background(
                    RoundedRectangle(cornerRadius: DesignSystem.Radius.large.rawValue)
                        .fill(.ultraThickMaterial)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: DesignSystem.Radius.large.rawValue)
                        .stroke(isAccessibilityGranted ? Color.green.opacity(0.3) : Color.gray.opacity(DesignSystem.Opacity.light),
                                lineWidth: DesignSystem.Layout.defaultStrokeWidth)
                )
            }
        }
        .padding(.horizontal, contentPadding)
        .frame(maxWidth: .infinity)
        .onAppear {
            checkPermissionStatus()
            if isTabSelected {
                startPermissionCheckTimer()
            }
        }
        .onDisappear {
            stopPermissionCheckTimer()
        }
        .onChange(of: isTabSelected) { oldValue, newValue in
            if newValue {
                // Tab is now selected
                startPermissionCheckTimer()
                checkPermissionStatus()
            } else {
                // Tab is now deselected
                stopPermissionCheckTimer()
            }
        }
    }

    private func checkPermissionStatus() {
        isAccessibilityGranted = TextCaptureService.isAccessibilityPermissionGranted()
    }

    private func startPermissionCheckTimer() {
        // Stop any existing timer first
        stopPermissionCheckTimer()

        // Create a new timer that checks every 2 seconds
        permissionCheckTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { _ in
            checkPermissionStatus()
        }
    }

    private func stopPermissionCheckTimer() {
        permissionCheckTimer?.invalidate()
        permissionCheckTimer = nil
    }

    private func openAccessibilitySettings() {
        // First try to trigger the permission prompt
        _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as NSString: true] as CFDictionary)

        // Then open system settings at the accessibility pane
        let prefURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
        NSWorkspace.shared.open(prefURL)
    }
}
