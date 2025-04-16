//
//  AppState.swift
//  Atmos
//
//  Created by AI on 4/15/25.
//

import Foundation
import SwiftUI

@MainActor
class ChatAppState: ObservableObject {
    @Published var chatViewModel = ChatViewModel()

    // Add any global app state here as needed
}
