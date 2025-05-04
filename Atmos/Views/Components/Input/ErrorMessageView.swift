//
//  ErrorMessageView.swift
//  Atmos
//
//  Created by AI on 4/15/25.
//

import SwiftUI

struct ErrorMessageView: View {
    var errorMessage: String?

    var body: some View {
        if let error = errorMessage {
            Text(error)
                .foregroundColor(DesignSystem.Colors.error)
                .font(DesignSystem.Typography.caption)
                .frame(maxWidth: .infinity, alignment: .leading)
                .paddingHorizontal(DesignSystem.Spacing.medium)
        }
    }
}

#Preview {
    VStack(spacing: DesignSystem.Spacing.large.rawValue) {
        ErrorMessageView(errorMessage: "Failed to capture screenshot: Operation canceled")
        ErrorMessageView(errorMessage: nil)
    }
    .padding()
}
