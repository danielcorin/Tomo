import SwiftUI
import KeyboardShortcuts

// Extend KeyboardShortcuts.Name with our custom shortcut names
extension KeyboardShortcuts.Name {
    /// Shortcut to show/hide the application
    static let toggleApp = Self("toggleApp", default: nil)

    /// Shortcut to capture selected text from other applications
    static let captureSelectedText = Self("captureSelectedText", default: nil)

    /// Shortcut to capture the current window
    static let captureWindow = Self("captureWindow", default: .init(.w, modifiers: [.command, .shift]))

    /// Shortcut to capture a selected portion of the screen
    static let captureInteractive = Self("captureInteractive", default: .init(.s, modifiers: [.command, .shift]))

    /// Shortcut to capture the full screen
    static let captureFullScreen = Self("captureFullScreen", default: .init(.f, modifiers: [.control, .option]))
}
