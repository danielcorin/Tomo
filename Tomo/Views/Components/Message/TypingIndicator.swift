//
//  TypingIndicator.swift
//  Tomo
//
//  Created by AI on 4/15/25.
//

import SwiftUI

struct TypingIndicator: View {
    @State private var animationPhase = 0
    private let timer = Timer.publish(every: 0.3, on: .main, in: .common).autoconnect()

    var body: some View {
        HStack(spacing: DesignSystem.Spacing.xs.value) {
            ForEach(0 ..< 3, id: \.self) { index in
                Circle()
                    .fill(Color.secondary)
                    .frame(width: 6, height: 6)
                    .opacity(animationPhase == index ? 1.0 : 0.4)
                    .scaleEffect(animationPhase == index ? 1.2 : 1.0)
                    .animation(.easeInOut(duration: DesignSystem.Duration.fast.value), value: animationPhase)
            }
        }
        .paddingVertical(DesignSystem.Spacing.small)
        .paddingHorizontal(DesignSystem.Spacing.small)
        .background(DesignSystem.Colors.textSecondary.opacity(DesignSystem.Opacity.ultraLight))
        .cornerRadius(DesignSystem.Radius.xl)
        .onReceive(timer) { _ in
            animationPhase = (animationPhase + 1) % 3
        }
    }
}

#Preview {
    TypingIndicator()
        .padding()
}
