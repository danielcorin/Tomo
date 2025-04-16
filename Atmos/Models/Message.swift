//
//  Message.swift
//  Atmos
//
//  Created by AI on 4/15/25.
//

import Foundation

enum MessageRole {
    case user
    case assistant
}

struct Message: Identifiable, Equatable {
    let id: UUID
    let role: MessageRole
    let content: String
    let timestamp: Date

    init(id: UUID = UUID(), role: MessageRole, content: String, timestamp: Date = Date()) {
        self.id = id
        self.role = role
        self.content = content
        self.timestamp = timestamp
    }
}
