import SwiftUI

struct ApiSettingsView: View {
    @Binding var apiKey: String
    @Binding var baseURL: String
    @Binding var model: String
    @Binding var isApiKeyVisible: Bool
    @State private var isCustomBaseURL: Bool = false
    @State private var showApiKeyTooltip: Bool = false

    let predefinedBaseURLs = [
        "OpenAI": "https://api.openai.com/v1",
        "Anthropic": "https://api.anthropic.com/v1",
        "OpenRouter": "https://openrouter.ai/api/v1/"
    ]

    let apiKeyUrls = [
        "https://api.openai.com/v1": "https://platform.openai.com/api-keys",
        "https://api.anthropic.com/v1": "https://console.anthropic.com/settings/keys",
        "https://openrouter.ai/api/v1/": "https://openrouter.ai/settings/keys"
    ]

    let contentPadding: CGFloat
    let placeholderBaseURL: String
    let placeholderModel: String

    var body: some View {
        VStack(spacing: DesignSystem.Spacing.large.rawValue) {

            // Base URL
            FormField(label: "Base URL", systemImage: "globe") {
                HStack(spacing: DesignSystem.Spacing.small.rawValue) {
                    Picker("", selection: Binding(
                        get: {
                            if isCustomBaseURL {
                                return ""
                            }
                            return baseURL
                        },
                        set: { newValue in
                            if newValue.isEmpty {
                                isCustomBaseURL = true
                            } else {
                                isCustomBaseURL = false
                                baseURL = newValue
                            }
                        }
                    )) {
                        ForEach(predefinedBaseURLs.sorted(by: { $0.key < $1.key }), id: \.key) { name, url in
                            Text(name).tag(url)
                        }
                        Text("Custom").tag("")
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .frame(width: 120)

                    if isCustomBaseURL {
                        TextField(placeholderBaseURL, text: $baseURL)
                            .textFieldStyle(.plain)
                    } else {
                        Text(baseURL)
                            .foregroundColor(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    if !baseURL.isEmpty && isCustomBaseURL {
                        ClearButton(action: { baseURL = "" })
                    }
                }
                .padding(DesignSystem.Spacing.base)
                .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: DesignSystem.Radius.large.rawValue))
                .overlay(
                    RoundedRectangle(cornerRadius: DesignSystem.Radius.large.rawValue)
                        .stroke(Color.gray.opacity(DesignSystem.Opacity.light), lineWidth: DesignSystem.Layout.defaultStrokeWidth)
                )
            }

            // API Key
            FormField(label: {
                HStack(spacing: DesignSystem.Spacing.xs.rawValue) {
                    Text("API Key")

                    Button(action: {
                        showApiKeyTooltip.toggle()
                    }) {
                        Image(systemName: "questionmark.circle")
                            .font(.caption)
                            .foregroundColor(DesignSystem.Colors.textSecondary)
                    }
                    .buttonStyle(.plain)
                    .modifier(HoverEffectModifier())
                    .popover(isPresented: $showApiKeyTooltip, arrowEdge: .top) {
                        VStack(alignment: .leading, spacing: DesignSystem.Spacing.small.rawValue) {
                            Text("Get API Key")
                                .font(.headline)
                                .padding(.bottom, 4)

                            if let keyUrl = apiKeyUrls[baseURL] {
                                Link(keyUrl, destination: URL(string: keyUrl)!)
                                    .foregroundColor(.blue)
                            } else {
                                Text("Select a provider to see where to get an API key")
                                    .foregroundColor(.secondary)
                                    .font(.callout)
                            }
                        }
                        .padding()
                        .frame(width: 300)
                    }
                }
            }, systemImage: "key.fill") {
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
        .onAppear {
            checkIfCustomBaseURL()
        }
    }

    private func getCurrentBaseURLName() -> String {
        for (name, url) in predefinedBaseURLs {
            if baseURL == url {
                return name
            }
        }
        return baseURL.isEmpty ? "Select API Provider" : "Custom"
    }

    private func checkIfCustomBaseURL() {
        isCustomBaseURL = !predefinedBaseURLs.values.contains(baseURL) && !baseURL.isEmpty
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
