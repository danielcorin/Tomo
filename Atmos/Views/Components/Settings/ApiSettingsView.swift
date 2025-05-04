import SwiftUI

struct ApiSettingsView: View {
    @Binding var apiKey: String
    @Binding var baseURL: String
    @Binding var model: String
    @Binding var isApiKeyVisible: Bool

    let contentPadding: CGFloat
    let placeholderBaseURL: String
    let placeholderModel: String

    var body: some View {
        VStack(spacing: DesignSystem.Spacing.large.rawValue) {
            // API Key
            FormField(label: "API Key", systemImage: "key.fill") {
                TextInputField(
                    text: $apiKey,
                    placeholder: "sk-...",
                    isSecure: !isApiKeyVisible,
                    trailingContent: {
                        HStack(spacing: DesignSystem.Spacing.xs.rawValue) {
                            if !apiKey.isEmpty {
                                ClearButton(action: { apiKey = "" })
                            }

                            ToggleVisibilityButton(isVisible: $isApiKeyVisible)
                        }
                    }
                )
            }

            // Base URL
            FormField(label: "Base URL", systemImage: "globe") {
                TextInputField(
                    text: $baseURL,
                    placeholder: placeholderBaseURL,
                    trailingContent: {
                        if !baseURL.isEmpty {
                            ClearButton(action: { baseURL = "" })
                        }
                    }
                )
            }

            // Model
            FormField(label: "Model", systemImage: "cpu") {
                TextInputField(
                    text: $model,
                    placeholder: placeholderModel,
                    trailingContent: {
                        if !model.isEmpty {
                            ClearButton(action: { model = "" })
                        }
                    }
                )
            }
        }
        .padding(.horizontal, contentPadding)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Supporting Views

struct TextInputField<TrailingContent: View>: View {
    @Binding var text: String
    let placeholder: String
    var isSecure: Bool = false
    @ViewBuilder let trailingContent: () -> TrailingContent

    var body: some View {
        HStack {
            if isSecure {
                SecureField(placeholder, text: $text)
                    .textFieldStyle(.plain)
            } else {
                TextField(placeholder, text: $text)
                    .textFieldStyle(.plain)
            }

            trailingContent()
        }
        .padding(DesignSystem.Spacing.base)
        .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: DesignSystem.Radius.large.rawValue))
        .overlay(
            RoundedRectangle(cornerRadius: DesignSystem.Radius.large.rawValue)
                .stroke(Color.gray.opacity(DesignSystem.Opacity.light), lineWidth: DesignSystem.Layout.defaultStrokeWidth)
        )
    }
}

struct ClearButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            SystemImage(
                "xmark.circle.fill",
                size: DesignSystem.Size.iconMedium,
                color: DesignSystem.Colors.textSecondary
            )
        }
        .buttonStyle(.plain)
        .modifier(HoverEffectModifier())
    }
}

struct ToggleVisibilityButton: View {
    @Binding var isVisible: Bool

    var body: some View {
        Button(action: { isVisible.toggle() }) {
            SystemImage(
                isVisible ? "eye.slash" : "eye",
                size: DesignSystem.Size.iconMedium,
                color: DesignSystem.Colors.textSecondary
            )
        }
        .buttonStyle(.plain)
        .modifier(HoverEffectModifier())
    }
}
