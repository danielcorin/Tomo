//
//  SendButtonView.swift
//  Tomo
//

import SwiftUI

struct SendButtonView: View {
    var isProcessing: Bool
    var isInputEmpty: Bool
    var isDisabled: Bool = false
    var onSend: () -> Void
    var onStop: () -> Void
    @State private var isHovering = false

    private var isSendDisabled: Bool {
        isInputEmpty || isDisabled
    }

    var body: some View {
        if isProcessing {
            Button(action: onStop) {
                buttonIcon("stop.circle.fill")
            }
            .buttonStyle(.plain)
            .withHoverEffectAndCursor($isHovering)
            .animate(DesignSystem.Duration.hover, value: isHovering)
            .help("Stop generating")
        } else {
            Button(action: onSend) {
                buttonIcon("arrow.up.circle.fill")
                    .opacity(isSendDisabled ? DesignSystem.Opacity.medium : DesignSystem.Opacity.full)
            }
            .buttonStyle(.plain)
            .withHoverEffectAndCursor($isHovering, isEnabled: !isSendDisabled)
            .animate(DesignSystem.Duration.hover, value: isHovering)
            .disabled(isSendDisabled)
            .help(isDisabled ? "Configure a provider to send messages" : "Send message")
        }
    }

    private func buttonIcon(_ systemName: String) -> some View {
        Image(systemName: systemName)
            .foregroundColor(DesignSystem.Colors.textPrimary)
            .font(.system(size: DesignSystem.Size.iconMedium))
            .frame(width: DesignSystem.Size.buttonControl, height: DesignSystem.Size.buttonControl)
            .background(isHovering ? DesignSystem.Colors.border : DesignSystem.Colors.background)
            .cornerRadius(DesignSystem.Radius.medium.value)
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
