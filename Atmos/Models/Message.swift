//
//  Message.swift
//  Atmos
//
//  Created by AI on 4/15/25.
//

import Foundation
import SwiftUI

enum MessageRole {
    case user
    case assistant
}

struct Message: Identifiable, Equatable {
    let id: UUID
    let role: MessageRole
    var content: String
    let timestamp: Date
    var wasTruncated: Bool = false
    var images: [NSImage] = []

    init(id: UUID = UUID(), role: MessageRole, content: String, timestamp: Date = Date(), wasTruncated: Bool = false, images: [NSImage] = []) {
        self.id = id
        self.role = role
        self.content = content
        self.timestamp = timestamp
        self.wasTruncated = wasTruncated
        self.images = images
    }
}
