//
//  SendButtonView.swift
//  Tomo
//
//  Created by AI on 4/15/25.
//

import SwiftUI

struct SendButtonView: View {
    var isProcessing: Bool
    var isInputEmpty: Bool
    var isDisabled: Bool = false
    var onSend: () -> Void
    var onStop: () -> Void
    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovering = false

    var body: some View {
        if isProcessing {
            Button(action: onStop) {
                Image(systemName: "stop.circle.fill")
                    .foregroundColor(DesignSystem.Colors.textPrimary)
                    .font(.system(size: DesignSystem.Size.iconMedium))
                    .frame(width: DesignSystem.Size.buttonControl, height: DesignSystem.Size.buttonControl)
                    .background(DesignSystem.Colors.background)
                    .cornerRadius(DesignSystem.Radius.medium.value)
            }
            .buttonStyle(.plain)
            .withHoverEffectAndCursor($isHovering)
            .help("Stop generating")
        } else {
            Button(action: onSend) {
                Image(systemName: "arrow.up.circle.fill")
                    .foregroundColor(colorScheme == .dark ? DesignSystem.Colors.textPrimary : DesignSystem.Colors.textPrimary)
                    .font(.system(size: DesignSystem.Size.iconMedium))
                    .frame(width: DesignSystem.Size.buttonControl, height: DesignSystem.Size.buttonControl)
                    .background(DesignSystem.Colors.background)
                    .cornerRadius(DesignSystem.Radius.medium.value)
                    .opacity((isInputEmpty || isDisabled) ? DesignSystem.Opacity.medium : DesignSystem.Opacity.full)
            }
            .buttonStyle(.plain)
            .withHoverEffectAndCursor($isHovering)
            .disabled(isInputEmpty || isDisabled)
            .help(isDisabled ? "Configure a provider to send messages" : "Send message")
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
