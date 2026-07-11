//
//  CodeBlockTopBarContainer.swift
//  Tomo
//

import SwiftUI

// A container to handle the hover state for the code block
struct CodeBlockTopBarContainer: View {
    let language: String
    let codeText: String
    @State private var isHovered = false

    var body: some View {
        CodeBlockTopBar(language: language, codeText: codeText, isHovered: $isHovered)
            .onHover { hovering in
                isHovered = hovering
            }
    }
}
