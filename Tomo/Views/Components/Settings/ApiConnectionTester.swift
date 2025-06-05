import SwiftUI
import SwiftOpenAI

struct ApiConnectionTester: View {
    @Binding var apiKey: String
    @Binding var baseURL: String
    @Binding var model: String

    @State private var apiTestStatus: ApiTestStatus = .none
    @State private var apiTestError: String = ""
    @State private var isTestingApi: Bool = false
    @State private var isDismissButtonHovered = false
    @State private var isTestButtonHovered = false

    enum ApiTestStatus {
        case none
        case success
        case failure
    }

    var body: some View {
        VStack(spacing: DesignSystem.Spacing.small.value) {
            // Compact Test API Connection Button
            Button(action: {
                Task {
                    await testApiConnection()
                }
            }) {
                HStack(spacing: DesignSystem.Spacing.small.value) {
                    Text("Test Connection")
                        .font(.caption)
                        .fontWeight(.medium)

                    Spacer()

                    // Fixed-width container for the icon to prevent layout shift
                    ZStack {
                        if isTestingApi {
                            ProgressView()
                                .controlSize(.mini)
                        } else {
                            SystemImage(
                                "arrow.clockwise",
                                size: DesignSystem.Size.iconSmall,
                                color: DesignSystem.Colors.textSecondary
                            )
                        }
                    }
                    .frame(width: 12, height: 12)
                }
                .padding(.horizontal, DesignSystem.Spacing.small.value)
                .padding(.vertical, DesignSystem.Spacing.xs.value)
                .background(
                    RoundedRectangle(cornerRadius: DesignSystem.Radius.base.value)
                        .fill(Color.gray.opacity(0.1))
                        .overlay(
                            RoundedRectangle(cornerRadius: DesignSystem.Radius.base.value)
                                .stroke(Color.gray.opacity(0.15), lineWidth: DesignSystem.Layout.defaultStrokeWidth)
                        )
                )
                .foregroundColor(DesignSystem.Colors.textSecondary)
            }
            .buttonStyle(PlainButtonStyle())
            .contentShape(RoundedRectangle(cornerRadius: DesignSystem.Radius.base.value))
            .withHoverEffectAndCursor($isTestButtonHovered)
            .disabled(isTestingApi || apiKey.isEmpty || model.isEmpty || baseURL.isEmpty)

            // Compact status display
            if apiTestStatus != .none {
                HStack(alignment: .top, spacing: DesignSystem.Spacing.xs.value) {
                    SystemImage(
                        apiTestStatus == .success ? "checkmark.circle.fill" : "xmark.circle.fill",
                        size: DesignSystem.Size.iconSmall,
                        color: apiTestStatus == .success ? DesignSystem.Colors.success : DesignSystem.Colors.error
                    )

                    VStack(alignment: .leading, spacing: 1) {
                        Text(apiTestStatus == .success ? "Connected" : "Failed")
                            .font(.caption2)
                            .fontWeight(.medium)
                            .foregroundColor(apiTestStatus == .success ? DesignSystem.Colors.success : DesignSystem.Colors.error)

                        if apiTestStatus == .failure && !apiTestError.isEmpty {
                            Text(apiTestError)
                                .font(.caption2)
                                .foregroundColor(DesignSystem.Colors.textSecondary)
                        }
                    }

                    Spacer()

                    // Compact dismiss button
                    Button(action: {
                        apiTestStatus = .none
                        apiTestError = ""
                    }) {
                        SystemImage(
                            "xmark",
                            size: DesignSystem.Size.iconSmall,
                            color: isDismissButtonHovered ? DesignSystem.Colors.textPrimary : DesignSystem.Colors.textSecondary
                        )
                        .padding(2)
                        .background(
                            Circle()
                                .fill(Color.gray.opacity(0.1))
                        )
                    }
                    .buttonStyle(PlainButtonStyle())
                    .withHoverEffectAndCursor($isDismissButtonHovered)
                }
                .padding(.horizontal, DesignSystem.Spacing.small.value)
                .padding(.vertical, DesignSystem.Spacing.xs.value)
                .background(
                    RoundedRectangle(cornerRadius: DesignSystem.Radius.base.value)
                        .fill(apiTestStatus == .success
                              ? DesignSystem.Colors.success.opacity(0.1)
                              : DesignSystem.Colors.error.opacity(0.1))
                        .overlay(
                            RoundedRectangle(cornerRadius: DesignSystem.Radius.base.value)
                                .stroke(apiTestStatus == .success
                                        ? DesignSystem.Colors.success.opacity(0.2)
                                        : DesignSystem.Colors.error.opacity(0.2),
                                        lineWidth: DesignSystem.Layout.defaultStrokeWidth)
                        )
                )
            }
        }
    }

    private func testApiConnection() async {
        isTestingApi = true
        apiTestStatus = .none
        apiTestError = ""

        // Save the configuration before testing
        UserDefaults.standard.set(baseURL, forKey: AppConfig.baseURLKey)
        UserDefaults.standard.set(model, forKey: AppConfig.modelKey)

        do {
            try KeychainService.save(key: AppConfig.apiKeyIdentifier, value: apiKey)

            // Reset the OpenAIService to use the new configuration
            OpenAIService.shared().reload()

            // Create a test message using SwiftOpenAI types
            let testMessage = ChatCompletionParameters.Message(
                role: .user,
                content: .text("hi")
            )

            // Try to make a chat request
            let _ = try await OpenAIService.shared().chat(messages: [testMessage])

            // If we reach here, the request was successful
            apiTestStatus = .success
        } catch {
            apiTestStatus = .failure
            apiTestError = error.localizedDescription
        }

        isTestingApi = false
    }
}
