//
//  TypingIndicator.swift
//  Atmos
//
//  Created by AI on 4/15/25.
//

import SwiftUI

struct TypingIndicator: View {
    @State private var animationPhase = 0
    private let timer = Timer.publish(every: 0.3, on: .main, in: .common).autoconnect()

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<3, id: \.self) { index in
                Circle()
                    .fill(Color.secondary)
                    .frame(width: 6, height: 6)
                    .opacity(animationPhase == index ? 1.0 : 0.4)
                    .scaleEffect(animationPhase == index ? 1.2 : 1.0)
                    .animation(.easeInOut(duration: 0.15), value: animationPhase)
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 6)
        .background(Color.secondary.opacity(0.15))
        .cornerRadius(16)
        .onReceive(timer) { _ in
            animationPhase = (animationPhase + 1) % 3
        }
    }
}

#Preview {
    TypingIndicator()
        .padding()
}
