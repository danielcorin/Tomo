import SwiftUI

struct TextInputField<TrailingContent: View>: View {
    @Binding var text: String
    let placeholder: String
    var isSecure: Bool = false
    var onSubmit: (() -> Void)? = nil
    @ViewBuilder let trailingContent: () -> TrailingContent

    var body: some View {
        HStack {
            if isSecure {
                SecureField(placeholder, text: $text)
                    .textFieldStyle(.plain)
                    .onSubmit {
                        onSubmit?()
                    }
            } else {
                TextField(placeholder, text: $text)
                    .textFieldStyle(.plain)
                    .onSubmit {
                        onSubmit?()
                    }
            }

            trailingContent()
        }
        .padding(DesignSystem.Spacing.base)
        .conditionalMaterial(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: DesignSystem.Radius.large.rawValue))
        .overlay(
            RoundedRectangle(cornerRadius: DesignSystem.Radius.large.rawValue)
                .stroke(Color.gray.opacity(DesignSystem.Opacity.light), lineWidth: DesignSystem.Layout.defaultStrokeWidth)
        )
    }
}
