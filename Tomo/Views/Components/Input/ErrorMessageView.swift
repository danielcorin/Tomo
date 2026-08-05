//
//  ErrorMessageView.swift
//  Tomo
//

import SwiftUI

struct ErrorMessageView: View {
    var errorMessage: String?
    var onDismiss: (() -> Void)? = nil

    var body: some View {
        if let error = errorMessage {
            HStack(alignment: .firstTextBaseline, spacing: DesignSystem.Spacing.small.rawValue) {
                SystemImage(
                    "exclamationmark.triangle.fill",
                    size: DesignSystem.Size.iconMedium,
                    color: DesignSystem.Colors.error,
                    opacity: DesignSystem.Opacity.full
                )

                Text(error)
                    .foregroundColor(DesignSystem.Colors.error)
                    .font(DesignSystem.Typography.caption)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if let onDismiss = onDismiss {
                    ClearButton(action: onDismiss)
                        .help("Dismiss")
                        .accessibilityLabel("Dismiss error")
                }
            }
            .paddingHorizontal(DesignSystem.Spacing.medium)
            .paddingVertical(DesignSystem.Spacing.small)
            .background(DesignSystem.Colors.error.opacity(DesignSystem.Opacity.ultraLight))
            .cornerRadius(DesignSystem.Radius.base)
            .overlay(
                RoundedRectangle(cornerRadius: DesignSystem.Radius.base.rawValue)
                    .stroke(
                        DesignSystem.Colors.error.opacity(DesignSystem.Opacity.light),
                        lineWidth: DesignSystem.Layout.defaultStrokeWidth
                    )
            )
            .padding(.bottom, DesignSystem.Spacing.small.rawValue)
            .transition(.opacity.combined(with: .move(edge: .bottom)))
        }
    }
}

#Preview {
    VStack(spacing: DesignSystem.Spacing.large.rawValue) {
        ErrorMessageView(errorMessage: "Failed to capture screenshot: Operation canceled", onDismiss: {})
        ErrorMessageView(errorMessage: nil)
    }
    .padding()
}
