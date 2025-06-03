import Foundation
import Cocoa
import OSLog

struct CapturedText {
    let text: String
    let sourceApp: String
    let bundleIdentifier: String?
    let timestamp: Date

    var formattedTimestamp: String {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter.string(from: timestamp)
    }
}

class TextCaptureService {
    private let logger = Logger(subsystem: "com.wvlen.Tomo", category: "TextCaptureService")

    // Static method to check if accessibility permissions are granted
    static func isAccessibilityPermissionGranted() -> Bool {
        return AXIsProcessTrusted()
    }

    // Convenience method to check and request permissions if needed
    static func validateAccessibilityPermission() async -> Bool {
        if isAccessibilityPermissionGranted() {
            return true
        }

        // Request permission via dialog
        let service = TextCaptureService()
        await MainActor.run {
            service.requestAccessibilityPermission()
        }

        // Give user time to approve permission
        do {
            try await Task.sleep(nanoseconds: 2_000_000_000) // 2 seconds
        } catch {
            return false
        }

        // Check again if permission was granted
        return isAccessibilityPermissionGranted()
    }

    func requestAccessibilityPermission() {
        logger.debug("Explicitly requesting accessibility permission")

        // Create an alert that will guide the user to System Preferences
        let alert = NSAlert()
        alert.messageText = "Accessibility Permission Required"
        alert.informativeText = """
        Tomo needs to access the Accessibility features to capture text from other applications.

        After clicking "Open System Settings":
        1. System Settings will open to the Privacy & Security > Accessibility panel
        2. Click the lock icon at the bottom left and authenticate if needed
        3. Find "Tomo" in the list or click "+" to add it
        4. Make sure the checkbox next to "Tomo" is checked
        5. Return to Tomo and try again
        """
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Cancel")

        let response = alert.runModal()

        if response == .alertFirstButtonReturn {
            // First attempt to directly use accessibility API to trigger system dialog
            _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as NSString: true] as CFDictionary)

            // Then open System Preferences at the Privacy & Security > Accessibility pane
            let prefURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
            NSWorkspace.shared.open(prefURL)
        }
    }

    func captureSelectedText() async throws -> CapturedText {
        // Check if accessibility is enabled
        if !TextCaptureService.isAccessibilityPermissionGranted() {
            // First try to request accessibility permission
            await MainActor.run {
                requestAccessibilityPermission()
            }

            // Give user time to approve permission
            try await Task.sleep(nanoseconds: 2_000_000_000) // 2 seconds

            // Check again if permission was granted
            if !TextCaptureService.isAccessibilityPermissionGranted() {
                throw TextCaptureError.accessibilityPermissionDenied
            }
        }

        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    // Get the frontmost application
                    guard let frontmostApp = NSWorkspace.shared.frontmostApplication else {
                        throw TextCaptureError.noFrontmostApp
                    }

                    let appName = frontmostApp.localizedName ?? "Unknown App"
                    let bundleIdentifier = frontmostApp.bundleIdentifier

                    // Use accessibility API to get selected text
                    guard let selectedText = self.getSelectedText() else {
                        throw TextCaptureError.noTextSelected
                    }

                    if selectedText.isEmpty {
                        throw TextCaptureError.noTextSelected
                    }

                    let capturedText = CapturedText(
                        text: selectedText,
                        sourceApp: appName,
                        bundleIdentifier: bundleIdentifier,
                        timestamp: Date()
                    )

                    continuation.resume(returning: capturedText)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func getSelectedText() -> String? {
        // Method 1: Try to get text from the system-wide accessibility API
        if let selectedText = getTextFromAccessibilityAPI(), !selectedText.isEmpty {
            return selectedText
        }

        // Method 2: Try to get text from the pasteboard after simulating Cmd+C
        return getTextFromPasteboard()
    }

    private func getTextFromAccessibilityAPI() -> String? {
        // Get the system-wide focused element
        let systemWideElement = AXUIElementCreateSystemWide()

        var focusedElement: CFTypeRef?
        let focusedResult = AXUIElementCopyAttributeValue(systemWideElement, kAXFocusedUIElementAttribute as CFString, &focusedElement)

        if focusedResult != .success {
            logger.debug("Failed to get focused element: \(focusedResult.rawValue)")
            return nil
        }

        // Make sure we got a valid element
        guard let element = focusedElement else {
            return nil
        }

        // Since AXUIElementCopyAttributeValue returns a CFTypeRef, we know it's an AXUIElement
        // but we'll check just to be safer
        if CFGetTypeID(element) != AXUIElementGetTypeID() {
            logger.debug("Focus is not on an accessible element")
            return nil
        }

        var selectedTextValue: CFTypeRef?
        let selectedTextResult = AXUIElementCopyAttributeValue(unsafeBitCast(element, to: AXUIElement.self),
                                                              kAXSelectedTextAttribute as CFString,
                                                              &selectedTextValue)

        if selectedTextResult != .success {
            logger.debug("Failed to get selected text: \(selectedTextResult.rawValue)")
            return nil
        }

        return selectedTextValue as? String
    }

    private func getTextFromPasteboard() -> String? {
        // Save current pasteboard contents
        let pasteboard = NSPasteboard.general
        let oldContents = pasteboard.string(forType: .string)

        // Simulate Cmd+C to copy selected text
        let source = CGEventSource(stateID: .hidSystemState)

        guard let source = source else {
            logger.error("Failed to create event source")
            return nil
        }

        // Press Command
        guard let cmdDown = CGEvent(keyboardEventSource: source, virtualKey: 0x37, keyDown: true) else {
            logger.error("Failed to create command key down event")
            return nil
        }

        // Press C
        guard let cDown = CGEvent(keyboardEventSource: source, virtualKey: 0x08, keyDown: true) else {
            logger.error("Failed to create C key down event")
            return nil
        }

        // Release C
        guard let cUp = CGEvent(keyboardEventSource: source, virtualKey: 0x08, keyDown: false) else {
            logger.error("Failed to create C key up event")
            return nil
        }

        // Release Command
        guard let cmdUp = CGEvent(keyboardEventSource: source, virtualKey: 0x37, keyDown: false) else {
            logger.error("Failed to create command key up event")
            return nil
        }

        // Add command flag to events
        cDown.flags = .maskCommand
        cUp.flags = .maskCommand

        // Post events
        cmdDown.post(tap: .cghidEventTap)
        cDown.post(tap: .cghidEventTap)
        cUp.post(tap: .cghidEventTap)
        cmdUp.post(tap: .cghidEventTap)

        // Small delay to give time for the copy operation
        usleep(50000) // 50ms

        // Get the text from the pasteboard
        let text = pasteboard.string(forType: .string)

        // Restore original pasteboard contents if needed
        if let oldContents = oldContents {
            pasteboard.clearContents()
            pasteboard.setString(oldContents, forType: .string)
        }

        return text
    }

    enum TextCaptureError: Error, LocalizedError {
        case noFrontmostApp
        case noTextSelected
        case accessibilityPermissionDenied

        var errorDescription: String? {
            switch self {
            case .noFrontmostApp:
                return "Could not determine the frontmost application"
            case .noTextSelected:
                return "No text is selected in the current application"
            case .accessibilityPermissionDenied:
                return "Accessibility permission is required to capture text"
            }
        }
    }
}
