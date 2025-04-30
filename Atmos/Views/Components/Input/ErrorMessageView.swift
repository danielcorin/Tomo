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
                .foregroundColor(.red)
                .font(.caption)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 10)
        }
    }
}

#Preview {
    VStack(spacing: 20) {
        ErrorMessageView(errorMessage: "Failed to capture screenshot: Operation canceled")
        ErrorMessageView(errorMessage: nil)
    }
    .padding()
}
