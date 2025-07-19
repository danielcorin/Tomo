import Foundation
import SwiftUI

@MainActor
class PersonaManager: ObservableObject {
    static let shared = PersonaManager()

    @Published var personas: [Persona] = []
    @Published var selectedPersona: Persona?

    private init() {
        loadPersonas()
    }

    // MARK: - Persistence

    private func loadPersonas() {
        // Always check for legacy system prompt first and migrate it
        if let existingSystemPrompt = UserDefaults.standard.string(forKey: AppConfig.systemPromptKey),
           !existingSystemPrompt.isEmpty
        {
            // Load existing personas if any
            if let data = UserDefaults.standard.data(forKey: AppConfig.personasKey),
               let decodedPersonas = try? JSONDecoder().decode([Persona].self, from: data)
            {
                personas = decodedPersonas
            } else {
                personas = []
            }

            // Check for name collision before migrating
            let migrationName = "(Migrated) Default"
            if !personas.contains(where: { $0.name == migrationName }) {
                // Create migrated persona only if no name collision
                let migratedPersona = Persona(
                    name: migrationName,
                    prompt: existingSystemPrompt
                )
                personas.append(migratedPersona)
                savePersonas()
            }

            // Clear the old system prompt key after migration attempt
            UserDefaults.standard.removeObject(forKey: AppConfig.systemPromptKey)
        } else {
            // No legacy prompt to migrate, load existing personas or create default
            if let data = UserDefaults.standard.data(forKey: AppConfig.personasKey),
               let decodedPersonas = try? JSONDecoder().decode([Persona].self, from: data)
            {
                personas = decodedPersonas
            }
        }

        // Load selected persona
        if let selectedPersonaIdString = UserDefaults.standard.string(forKey: AppConfig.selectedPersonaKey),
           let selectedPersonaId = UUID(uuidString: selectedPersonaIdString),
           let persona = personas.first(where: { $0.id == selectedPersonaId })
        {
            selectedPersona = persona
        } else {
            // No stored selection or persona not found - keep as nil (represents "none")
            selectedPersona = nil
        }
    }

    private func savePersonas() {
        if let encoded = try? JSONEncoder().encode(personas) {
            UserDefaults.standard.set(encoded, forKey: AppConfig.personasKey)
        }
    }

    private func saveSelectedPersona() {
        if let selectedPersona = selectedPersona {
            UserDefaults.standard.set(selectedPersona.id.uuidString, forKey: AppConfig.selectedPersonaKey)
        } else {
            UserDefaults.standard.removeObject(forKey: AppConfig.selectedPersonaKey)
        }
    }

    // MARK: - CRUD Operations

    func createPersona(name: String, prompt: String) {
        let newPersona = Persona(name: name, prompt: prompt)
        personas.append(newPersona)
        savePersonas()
    }

    func updatePersona(_ persona: Persona, name: String, prompt: String) {
        guard let index = personas.firstIndex(where: { $0.id == persona.id }) else { return }

        personas[index].updateName(name)
        personas[index].updatePrompt(prompt)

        // Update selected persona if it's the one being edited
        if selectedPersona?.id == persona.id {
            selectedPersona = personas[index]
            saveSelectedPersona()
        }

        savePersonas()
    }

    func deletePersona(_ persona: Persona) {
        // If deleting the selected persona, clear selection
        if selectedPersona?.id == persona.id {
            clearSelection()
        }

        personas.removeAll { $0.id == persona.id }
        savePersonas()
    }

    func selectPersona(_ persona: Persona) {
        selectedPersona = persona
        saveSelectedPersona()
    }

    func clearSelection() {
        selectedPersona = nil
        saveSelectedPersona()
    }

    // MARK: - Utility Methods

    func suggestUniqueName(for baseName: String) -> String {
        let existingNames = personas.map { $0.name }

        if !existingNames.contains(baseName) {
            return baseName
        }

        var counter = 2
        var suggestedName = "\(baseName) \(counter)"

        while existingNames.contains(suggestedName) {
            counter += 1
            suggestedName = "\(baseName) \(counter)"
        }

        return suggestedName
    }

    /// Finds the index of the currently selected persona in a given list
    /// - Parameters:
    ///   - personas: The list of personas to search in
    ///   - shouldShowNoneOption: Whether the "None" option is included at index 0
    /// - Returns: The index of the selected persona, or the appropriate fallback index
    func findSelectedPersonaIndex(in personas: [Persona], shouldShowNoneOption: Bool) -> Int {
        guard let selectedPersona = selectedPersona else {
            return shouldShowNoneOption ? 0 : -1
        }

        for (index, persona) in personas.enumerated() {
            if persona.id == selectedPersona.id {
                return shouldShowNoneOption ? index + 1 : index
            }
        }
        return shouldShowNoneOption ? 0 : -1
    }

    var currentSystemPrompt: String {
        return selectedPersona?.prompt ?? ""
    }
}
