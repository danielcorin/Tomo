import Foundation

struct Persona: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    var prompt: String
    let createdAt: Date
    var updatedAt: Date

    init(name: String, prompt: String) {
        self.id = UUID()
        self.name = name
        self.prompt = prompt
        self.createdAt = Date()
        self.updatedAt = Date()
    }

    mutating func updatePrompt(_ newPrompt: String) {
        self.prompt = newPrompt
        self.updatedAt = Date()
    }

    mutating func updateName(_ newName: String) {
        self.name = newName
        self.updatedAt = Date()
    }
}
