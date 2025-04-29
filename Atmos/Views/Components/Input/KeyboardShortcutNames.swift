import SwiftUI
import KeyboardShortcuts

// Extend KeyboardShortcuts.Name with our custom shortcut names
extension KeyboardShortcuts.Name {
    static let toggleApp = Self("toggleApp", default: nil)
    static let captureSelectedText = Self("captureSelectedText", default: nil)
    static let captureWindow = Self("captureWindow", default: .init(.w, modifiers: [.command, .shift]))
    static let captureInteractive = Self("captureInteractive", default: .init(.s, modifiers: [.command, .shift]))
}
