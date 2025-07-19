import Foundation

struct Persona: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    var prompt: String
    let createdAt: Date
    var updatedAt: Date

    init(name: String, prompt: String) {
        id = UUID()
        self.name = name
        self.prompt = prompt
        createdAt = Date()
        updatedAt = Date()
    }

    mutating func updatePrompt(_ newPrompt: String) {
        prompt = newPrompt
        updatedAt = Date()
    }

    mutating func updateName(_ newName: String) {
        name = newName
        updatedAt = Date()
    }
}
