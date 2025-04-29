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
        VStack(spacing: 16) {
            // API Key
            FormField(label: "API Key", systemImage: "key.fill") {
                HStack(spacing: 4) {
                    if isApiKeyVisible {
                        TextField("sk-...", text: $apiKey)
                            .textFieldStyle(.plain)
                    } else {
                        SecureField("sk-...", text: $apiKey)
                            .textFieldStyle(.plain)
                    }

                    if !apiKey.isEmpty {
                        Button(action: {
                            apiKey = ""
                        }) {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 14))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .modifier(HoverEffectModifier())
                    }

                    Button(action: {
                        isApiKeyVisible.toggle()
                    }) {
                        Image(systemName: isApiKeyVisible ? "eye.slash" : "eye")
                            .font(.system(size: 14))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .modifier(HoverEffectModifier())
                }
                .padding(8)
                .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.gray.opacity(0.2), lineWidth: 1)
                )
            }

            // Base URL
            FormField(label: "Base URL", systemImage: "globe") {
                HStack {
                    TextField(placeholderBaseURL, text: $baseURL)
                        .textFieldStyle(.plain)

                    if !baseURL.isEmpty {
                        Button(action: {
                            baseURL = ""
                        }) {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 14))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .modifier(HoverEffectModifier())
                    }
                }
                .padding(8)
                .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.gray.opacity(0.2), lineWidth: 1)
                )
            }

            // Model
            FormField(label: "Model", systemImage: "cpu") {
                HStack {
                    TextField(placeholderModel, text: $model)
                        .textFieldStyle(.plain)

                    if !model.isEmpty {
                        Button(action: {
                            model = ""
                        }) {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 14))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .modifier(HoverEffectModifier())
                    }
                }
                .padding(8)
                .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.gray.opacity(0.2), lineWidth: 1)
                )
            }
        }
        .padding(.horizontal, contentPadding)
        .frame(maxWidth: .infinity)
    }
}
