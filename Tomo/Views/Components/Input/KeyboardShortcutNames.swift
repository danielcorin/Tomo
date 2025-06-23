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

    /// Shortcut to move window to left side of screen
    static let moveWindowLeft = Self("moveWindowLeft", default: .init(.leftArrow, modifiers: [.control, .command]))

    /// Shortcut to move window to right side of screen
    static let moveWindowRight = Self("moveWindowRight", default: .init(.rightArrow, modifiers: [.control, .command]))

    /// Shortcut to move window to top of screen
    static let moveWindowTop = Self("moveWindowTop", default: .init(.upArrow, modifiers: [.control, .command]))

    /// Shortcut to move window to bottom of screen
    static let moveWindowBottom = Self("moveWindowBottom", default: .init(.downArrow, modifiers: [.control, .command]))

    /// Shortcut to show model selector
    static let showModelSelector = Self("showModelSelector", default: .init(.k, modifiers: [.command]))

    /// Shortcut to show persona selector
    static let showPersonaSelector = Self("showPersonaSelector", default: .init(.p, modifiers: [.command]))
}
