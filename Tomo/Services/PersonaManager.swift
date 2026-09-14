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
        let storedBlobIsCorrupt = !loadStoredPersonas()

        if let existingSystemPrompt = UserDefaults.standard.string(forKey: AppConfig.systemPromptKey),
           !existingSystemPrompt.isEmpty
        {
            guard !storedBlobIsCorrupt else {
                return
            }

            let migrationName = "(Migrated) Default"
            if !personas.contains(where: { $0.name == migrationName }) {
                let migratedPersona = Persona(
                    name: migrationName,
                    prompt: existingSystemPrompt
                )
                personas.append(migratedPersona)
                savePersonas()
            }

            UserDefaults.standard.removeObject(forKey: AppConfig.systemPromptKey)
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

    private func loadStoredPersonas() -> Bool {
        guard let data = UserDefaults.standard.data(forKey: AppConfig.personasKey) else {
            personas = []
            return true
        }

        do {
            personas = try JSONDecoder().decode([Persona].self, from: data)
            return true
        } catch {
            personas = []
            print("PersonaManager: failed to decode stored personas; preserving stored data. Error: \(error)")
            return false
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

    func cliPersonaInfos() -> [TomoPersonaInfo] {
        personas.map { persona in
            TomoPersonaInfo(
                id: persona.id.uuidString.lowercased(),
                name: persona.name,
                prompt: persona.prompt,
                createdAt: persona.createdAt,
                updatedAt: persona.updatedAt,
                isSelected: persona.id == selectedPersona?.id
            )
        }
    }

    func cliPersona(matching identifier: String) throws -> Persona {
        let query = identifier.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            throw CompanionError.invalidArgument("Persona identifier cannot be empty.")
        }
        if let id = UUID(uuidString: query),
           let persona = personas.first(where: { $0.id == id }) {
            return persona
        }
        let matches = personas.filter {
            $0.name.caseInsensitiveCompare(query) == .orderedSame
        }
        guard matches.count == 1, let persona = matches.first else {
            if matches.count > 1 {
                throw CompanionError.invalidArgument(
                    "Persona '\(identifier)' is ambiguous; use its UUID."
                )
            }
            throw CompanionError.invalidArgument("Persona '\(identifier)' does not exist.")
        }
        return persona
    }

    func cliCreatePersona(_ input: TomoPersonaInput) throws -> Persona {
        let name = try requiredPersonaValue(input.name, label: "Persona name")
        let prompt = try requiredPersonaValue(input.prompt, label: "Persona prompt")
        let persona = Persona(name: name, prompt: prompt)
        personas.append(persona)
        savePersonas()
        return persona
    }

    func cliUpdatePersona(_ input: TomoPersonaInput) throws -> Persona {
        let identifier = try requiredPersonaValue(input.identifier, label: "Persona identifier")
        let existing = try cliPersona(matching: identifier)
        guard let index = personas.firstIndex(where: { $0.id == existing.id }) else {
            throw CompanionError.protocolFailure("The selected persona disappeared.")
        }
        if let name = input.name {
            personas[index].updateName(try requiredPersonaValue(name, label: "Persona name"))
        }
        if let prompt = input.prompt {
            personas[index].updatePrompt(try requiredPersonaValue(prompt, label: "Persona prompt"))
        }
        if input.name == nil, input.prompt == nil {
            throw CompanionError.invalidArgument("Provide --name and/or --prompt to update.")
        }
        if selectedPersona?.id == existing.id {
            selectedPersona = personas[index]
            saveSelectedPersona()
        }
        savePersonas()
        return personas[index]
    }

    private func requiredPersonaValue(_ value: String?, label: String) throws -> String {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmed.isEmpty else {
            throw CompanionError.invalidArgument("\(label) is required.")
        }
        return trimmed
    }
}
