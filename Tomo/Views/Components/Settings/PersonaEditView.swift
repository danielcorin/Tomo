import SwiftUI
import AppKit

struct PersonaEditView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var personaManager: PersonaManager

    let persona: Persona?
    let contentPadding: CGFloat

    @State private var name: String = ""
    @State private var prompt: String = ""
    @State private var showAlert = false
    @State private var alertMessage = ""

    private var isEditing: Bool {
        persona != nil && !persona!.name.isEmpty
    }

    private var title: String {
        isEditing ? "Edit Persona" : "New Persona"
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    init(persona: Persona? = nil, contentPadding: CGFloat) {
        self.persona = persona
        self.contentPadding = contentPadding
    }

    var body: some View {
        VStack(spacing: DesignSystem.Spacing.large.rawValue) {
            SheetHeaderView(
                title: title,
                contentPadding: contentPadding,
                onClose: { dismiss() }
            )

            ScrollView {
                VStack(spacing: DesignSystem.Spacing.large.rawValue) {
                    nameSection
                    promptSection
                    actionButtons
                }
                .padding(.horizontal, contentPadding)
            }

            Spacer()
        }
        .frame(minWidth: 500, minHeight: 400)
        .onAppear {
            loadPersonaData()
        }
        .alert(alertMessage, isPresented: $showAlert) {
            Button("OK", role: .cancel) {}
        }
    }

    private var nameSection: some View {
        FormField(label: "Persona Name", systemImage: "person.crop.circle") {
            TextInputField(
                text: $name,
                placeholder: "Enter persona name...",
                onSubmit: {
                    if canSave {
                        savePersona()
                    }
                },
                trailingContent: {
                    if !name.isEmpty {
                        ClearButton(action: { name = "" })
                    }
                }
            )
        }
    }

    private var promptSection: some View {
        FormField(label: "System Prompt", systemImage: "text.bubble") {
            NativeTextEditor(
                text: $prompt,
                placeholder: "Enter instructions for the AI assistant...",
                minHeight: 200
            )
            .frame(minHeight: 200, maxHeight: 300)
            .padding(8)
            .conditionalMaterial(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: DesignSystem.Radius.large.rawValue))
            .overlay(
                RoundedRectangle(cornerRadius: DesignSystem.Radius.large.rawValue)
                    .stroke(Color.gray.opacity(DesignSystem.Opacity.light), lineWidth: DesignSystem.Layout.defaultStrokeWidth)
            )
        }
    }

    private var actionButtons: some View {
        HStack(spacing: DesignSystem.Spacing.medium.rawValue) {
            Button("Cancel") {
                dismiss()
            }
            .buttonStyle(.bordered)
            .keyboardShortcut(.escape, modifiers: [])

            Spacer()

            Button(isEditing ? "Save Changes" : "Create Persona") {
                savePersona()
            }
            .disabled(!canSave)
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.return, modifiers: [.command])
        }
        .padding(.top, DesignSystem.Spacing.medium.rawValue)
    }

    private func loadPersonaData() {
        if let persona = persona {
            name = persona.name
            prompt = persona.prompt
        } else {
            name = ""
            prompt = ""
        }
    }

    private func savePersona() {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedPrompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmedName.isEmpty else {
            showAlert(message: "Please enter a persona name.")
            return
        }

        // Check for reserved name "None" (case-insensitive)
        if trimmedName.lowercased() == "none" {
            showAlert(message: "The name 'None' is reserved and cannot be used for a persona.")
            return
        }

        // Check for duplicate names (excluding current persona if editing)
        let existingNames = personaManager.personas.compactMap { existingPersona -> String? in
            if isEditing && existingPersona.id == persona!.id {
                return nil // Exclude current persona when editing
            }
            return existingPersona.name
        }

        if existingNames.contains(trimmedName) {
            showAlert(message: "A persona with this name already exists. Please choose a different name.")
            return
        }

        if isEditing {
            // Update existing persona
            personaManager.updatePersona(persona!, name: trimmedName, prompt: trimmedPrompt)
        } else {
            // Create new persona
            personaManager.createPersona(name: trimmedName, prompt: trimmedPrompt)
        }

        dismiss()
    }

    private func showAlert(message: String) {
        alertMessage = message
        showAlert = true
    }
}

// Reuse the NativeTextEditor from SystemPromptSettingsView
struct NativeTextEditor: NSViewRepresentable {
    @Binding var text: String
    var placeholder: String
    var minHeight: CGFloat = 80
    var onChange: ((String) -> Void)?

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        let textView = scrollView.documentView as! NSTextView

        // Configure scroll view to hide scroll bars when not needed
        scrollView.autohidesScrollers = true
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.scrollerStyle = .overlay

        // Configure text view
        textView.delegate = context.coordinator
        textView.isEditable = true
        textView.isSelectable = true
        textView.allowsUndo = true
        textView.drawsBackground = false
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = CGSize(width: 0, height: CGFloat.greatestFiniteMagnitude)

        // Hide gutter/line numbers
        textView.isRulerVisible = false
        scrollView.hasVerticalRuler = false
        scrollView.hasHorizontalRuler = false

        textView.string = text

        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        let textView = scrollView.documentView as! NSTextView

        if textView.string != text {
            textView.string = text
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    class Coordinator: NSObject, NSTextViewDelegate {
        var parent: NativeTextEditor

        init(_ parent: NativeTextEditor) {
            self.parent = parent
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            parent.text = textView.string
            parent.onChange?(textView.string)
        }
    }
}
