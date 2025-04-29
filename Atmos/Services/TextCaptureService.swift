import Foundation
import Cocoa
import OSLog

struct CapturedText {
    let text: String
    let sourceApp: String
    let timestamp: Date

    var formattedTimestamp: String {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter.string(from: timestamp)
    }
}

class TextCaptureService {
    private let logger = Logger(subsystem: "com.wvlen.Atmos", category: "TextCaptureService")

    func captureSelectedText() async throws -> CapturedText {
        // Check if accessibility is enabled
        let checkOptionsPrompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as NSString
        let options = [checkOptionsPrompt: true] as CFDictionary
        let accessibilityEnabled = AXIsProcessTrustedWithOptions(options)

        if !accessibilityEnabled {
            throw TextCaptureError.accessibilityPermissionDenied
        }

        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    // Get the frontmost application
                    guard let frontmostApp = NSWorkspace.shared.frontmostApplication else {
                        throw TextCaptureError.noFrontmostApp
                    }

                    let appName = frontmostApp.localizedName ?? "Unknown App"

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
        // Check if we have accessibility permissions
        let checkOptionsPrompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as NSString
        let options = [checkOptionsPrompt: true] as CFDictionary
        let accessibilityEnabled = AXIsProcessTrustedWithOptions(options)

        if !accessibilityEnabled {
            logger.error("Accessibility permissions not granted")
            return nil
        }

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
