//
//  TypingIndicator.swift
//  Tomo
//

import SwiftUI

struct TypingIndicator: View {
    @State private var animationPhase = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let timer = Timer.publish(every: 0.3, on: .main, in: .common).autoconnect()

    var body: some View {
        HStack(spacing: DesignSystem.Spacing.xs.value) {
            ForEach(0 ..< 3, id: \.self) { index in
                Circle()
                    .fill(Color.secondary)
                    .frame(width: 6, height: 6)
                    .opacity(reduceMotion || animationPhase == index ? 1.0 : 0.3)
                    .animation(
                        reduceMotion
                            ? nil
                            : .easeInOut(duration: 0.3),
                        value: animationPhase
                    )
            }
        }
        .paddingVertical(DesignSystem.Spacing.small)
        .paddingHorizontal(DesignSystem.Spacing.small)
        .background(DesignSystem.Colors.textSecondary.opacity(DesignSystem.Opacity.ultraLight))
        .cornerRadius(DesignSystem.Radius.xl)
        .onReceive(timer) { _ in
            guard !reduceMotion else { return }
            animationPhase = (animationPhase + 1) % 3
        }
    }
}

#Preview {
    TypingIndicator()
        .padding()
}
