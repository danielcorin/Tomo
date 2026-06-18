//
//  OptimizedCodeView.swift
//  Tomo
//
//  Created by AI on 4/16/25.
//

import SwiftUI

// Optimized view for large code blocks using plain SwiftUI Text
struct OptimizedCodeView: View {
    let code: String
    let language: String
    let colorScheme: ColorScheme

    var body: some View {
        // For large code blocks, use plain SwiftUI Text with monospace font
        // This is more efficient than syntax highlighting but still performs well
        Text(code)
            .font(.system(size: 12))
            .fontDesign(.monospaced)
            .foregroundColor(DesignSystem.Colors.textPrimary)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
