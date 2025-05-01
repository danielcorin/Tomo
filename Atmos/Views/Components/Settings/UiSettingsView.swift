import SwiftUI

struct UiSettingsView: View {
    @Binding var hideInputButtons: Bool
    @State private var toggleState: Bool
    let contentPadding: CGFloat

    init(hideInputButtons: Binding<Bool>, contentPadding: CGFloat) {
        self._hideInputButtons = hideInputButtons
        self._toggleState = State(initialValue: hideInputButtons.wrappedValue)
        self.contentPadding = contentPadding
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Input area settings
            FormField(label: "Chat Input", systemImage: "bubble.left.and.text.bubble.right") {
                VStack(alignment: .leading, spacing: 12) {
                    Toggle("Hide input buttons (full-width text editor)", isOn: $toggleState)
                        .onChange(of: toggleState) { oldValue, newValue in
                            hideInputButtons = newValue
                            // Update UserDefaults immediately
                            UserDefaults.standard.set(newValue, forKey: "hideInputButtons")
                            // Post notification for immediate UI update
                            NotificationCenter.default.post(name: NSNotification.Name("InputSettingsChanged"), object: nil)
                        }
                        .padding(.vertical, 8)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.gray.opacity(0.2), lineWidth: 1)
                )
            }
        }
        .padding(.horizontal, contentPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
