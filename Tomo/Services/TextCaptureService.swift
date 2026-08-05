import Cocoa
import Foundation
import OSLog

struct CapturedText: Identifiable {
    let id: UUID
    let text: String
    let sourceApp: String
    let bundleIdentifier: String?
    let timestamp: Date

    init(
        id: UUID = UUID(),
        text: String,
        sourceApp: String,
        bundleIdentifier: String?,
        timestamp: Date
    ) {
        self.id = id
        self.text = text
        self.sourceApp = sourceApp
        self.bundleIdentifier = bundleIdentifier
        self.timestamp = timestamp
    }

    var formattedTimestamp: String {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter.string(from: timestamp)
    }
}

@MainActor
class TextCaptureService {
    private let logger = Logger(subsystem: AppConfig.loggingSubsystem, category: "TextCaptureService")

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
            requestAccessibilityPermission()

            // Give user time to approve permission
            try await Task.sleep(nanoseconds: 2_000_000_000) // 2 seconds

            // Check again if permission was granted
            if !TextCaptureService.isAccessibilityPermissionGranted() {
                throw TextCaptureError.accessibilityPermissionDenied
            }
        }

        // Get the frontmost application
        guard let frontmostApp = NSWorkspace.shared.frontmostApplication else {
            throw TextCaptureError.noFrontmostApp
        }

        let appName = frontmostApp.localizedName ?? "Unknown App"
        let bundleIdentifier = frontmostApp.bundleIdentifier

        // Use accessibility API to get selected text
        guard let selectedText = await getSelectedText() else {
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

        return capturedText
    }

    private func getSelectedText() async -> String? {
        // Method 1: Try to get text from the system-wide accessibility API
        if let selectedText = getTextFromAccessibilityAPI(), !selectedText.isEmpty {
            return selectedText
        }

        // Method 2: Try to get text from the pasteboard after simulating Cmd+C
        return await getTextFromPasteboard()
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
        let selectedTextResult = AXUIElementCopyAttributeValue(element as! AXUIElement,
                                                               kAXSelectedTextAttribute as CFString,
                                                               &selectedTextValue)

        if selectedTextResult != .success {
            logger.debug("Failed to get selected text: \(selectedTextResult.rawValue)")
            return nil
        }

        return selectedTextValue as? String
    }

    private func getTextFromPasteboard() async -> String? {
        let pasteboard = NSPasteboard.general
        let savedItems = savePasteboardItems(pasteboard)
        let initialChangeCount = pasteboard.changeCount

        guard simulateCopyKeystroke() else {
            return nil
        }

        let captured = await pollForPasteboardText(pasteboard, after: initialChangeCount)
        restorePasteboardItems(savedItems, to: pasteboard)
        return captured
    }

    private func savePasteboardItems(_ pasteboard: NSPasteboard) -> [NSPasteboardItem] {
        guard let items = pasteboard.pasteboardItems else { return [] }
        return items.map { item in
            let copy = NSPasteboardItem()
            for type in item.types {
                if let data = item.data(forType: type) {
                    copy.setData(data, forType: type)
                }
            }
            return copy
        }
    }

    private func restorePasteboardItems(_ items: [NSPasteboardItem], to pasteboard: NSPasteboard) {
        pasteboard.clearContents()
        guard !items.isEmpty else { return }
        pasteboard.writeObjects(items)
    }

    private func simulateCopyKeystroke() -> Bool {
        guard let source = CGEventSource(stateID: .hidSystemState) else {
            logger.error("Failed to create event source")
            return false
        }

        guard let cmdDown = CGEvent(keyboardEventSource: source, virtualKey: 0x37, keyDown: true),
              let cDown = CGEvent(keyboardEventSource: source, virtualKey: 0x08, keyDown: true),
              let cUp = CGEvent(keyboardEventSource: source, virtualKey: 0x08, keyDown: false),
              let cmdUp = CGEvent(keyboardEventSource: source, virtualKey: 0x37, keyDown: false) else {
            logger.error("Failed to create copy keystroke events")
            return false
        }

        cDown.flags = .maskCommand
        cUp.flags = .maskCommand

        cmdDown.post(tap: .cghidEventTap)
        cDown.post(tap: .cghidEventTap)
        cUp.post(tap: .cghidEventTap)
        cmdUp.post(tap: .cghidEventTap)
        return true
    }

    private func pollForPasteboardText(_ pasteboard: NSPasteboard, after initialChangeCount: Int) async -> String? {
        let maxAttempts = 20
        let intervalNanoseconds: UInt64 = 25_000_000 // 25ms per attempt, up to 500ms total

        for _ in 0..<maxAttempts {
            do {
                try await Task.sleep(nanoseconds: intervalNanoseconds)
            } catch {
                return nil
            }

            if pasteboard.changeCount != initialChangeCount {
                return pasteboard.string(forType: .string)
            }
        }

        return nil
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
