//
//  SendButtonView.swift
//  Atmos
//
//  Created by AI on 4/15/25.
//

import SwiftUI

struct SendButtonView: View {
    var isProcessing: Bool
    var isInputEmpty: Bool
    var onSend: () -> Void
    var onStop: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if isProcessing {
            Button(action: onStop) {
                Image(systemName: "stop.circle")
                    .foregroundColor(Color.red)
                    .font(.system(size: 12))
                    .frame(width: 24, height: 24)
                    .background(Color.gray.opacity(0.2))
                    .cornerRadius(8)
            }
            .buttonStyle(.plain)
            .help("Stop generating")
        } else {
            Button(action: onSend) {
                Image(systemName: "arrow.up.circle.fill")
                    .foregroundColor(colorScheme == .dark ? Color.white : Color.black)
                    .font(.system(size: 12))
                    .frame(width: 24, height: 24)
                    .background(Color.gray.opacity(0.2))
                    .cornerRadius(8)
            }
            .buttonStyle(.plain)
            .disabled(isInputEmpty)
            .help("Send message")
        }
    }
}

#Preview {
    VStack(spacing: 20) {
        SendButtonView(isProcessing: false, isInputEmpty: false, onSend: {}, onStop: {})
        SendButtonView(isProcessing: true, isInputEmpty: false, onSend: {}, onStop: {})
        SendButtonView(isProcessing: false, isInputEmpty: true, onSend: {}, onStop: {})
    }
    .padding()
}
