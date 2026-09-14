//
//  Message.swift
//  Tomo
//

import Foundation
import SwiftUI

enum MessageRole: Sendable {
    case user
    case assistant
    case system
}

struct Message: Identifiable, Equatable, Sendable {
    let id: UUID
    let role: MessageRole
    var content: String
    /// Provider-supplied thinking text, separate from the answer and conversation input.
    var thinking: String = ""
    var isThinking: Bool = false
    let timestamp: Date
    var wasTruncated: Bool = false
    var images: [MessageImage] = []
    var texts: [MessageText] = []
    var modelName: String = ""
    var error: String?
    var personaId: UUID?

    init(id: UUID = UUID(), role: MessageRole, content: String, timestamp: Date = Date(), wasTruncated: Bool = false, images: [NSImage] = [], texts: [MessageText] = [], modelName: String = "", error: String? = nil, personaId: UUID? = nil) {
        self.id = id
        self.role = role
        self.content = content
        self.timestamp = timestamp
        self.wasTruncated = wasTruncated
        self.modelName = modelName
        self.error = error
        self.personaId = personaId

        // Convert NSImage array to MessageImage array
        self.images = images.map { MessageImage(image: $0, timestamp: timestamp) }
        self.texts = texts
    }

    // Convenience initializer for backward compatibility
    init(id: UUID = UUID(), role: MessageRole, content: String, timestamp: Date = Date(), wasTruncated: Bool = false, messageImages: [MessageImage] = [], texts: [MessageText] = [], modelName: String = "", error: String? = nil, personaId: UUID? = nil) {
        self.id = id
        self.role = role
        self.content = content
        self.timestamp = timestamp
        self.wasTruncated = wasTruncated
        images = messageImages
        self.texts = texts
        self.modelName = modelName
        self.error = error
        self.personaId = personaId
    }
}
