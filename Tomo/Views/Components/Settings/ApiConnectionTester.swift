import SwiftUI
import SwiftOpenAI

struct ApiConnectionTester: View {
    @Binding var apiKey: String
    @Binding var baseURL: String
    @Binding var model: String

    @State private var apiTestStatus: ApiTestStatus = .none
    @State private var apiTestError: String = ""
    @State private var isTestingApi: Bool = false

    enum ApiTestStatus {
        case none
        case success
        case failure
    }

    var body: some View {
        VStack(spacing: DesignSystem.Spacing.medium.rawValue) {
            // Test API Connection Button
            Button(action: {
                Task {
                    await testApiConnection()
                }
            }) {
                HStack {
                    Text("Test Connection")
                        .fontWeight(.regular)

                    Spacer()

                    // Fixed-width container for the icon to prevent layout shift
                    ZStack {
                        if isTestingApi {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 14))
                        }
                    }
                    .frame(width: 20, height: 20)
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, DesignSystem.Spacing.medium.rawValue)
                .padding(.vertical, DesignSystem.Spacing.base.rawValue)
                .background(
                    RoundedRectangle(cornerRadius: DesignSystem.Radius.large.rawValue)
                        .fill(Color.gray.opacity(0.15))
                        .overlay(
                            RoundedRectangle(cornerRadius: DesignSystem.Radius.large.rawValue)
                                .stroke(Color.gray.opacity(0.2), lineWidth: 1)
                        )
                )
                .foregroundColor(DesignSystem.Colors.textPrimary)
            }
            .buttonStyle(PlainButtonStyle())
            .disabled(isTestingApi || apiKey.isEmpty || model.isEmpty || baseURL.isEmpty)

            // Display test result if available
            if apiTestStatus != .none {
                HStack(alignment: .center, spacing: DesignSystem.Spacing.small.rawValue) {
                    // Status icon with consistent size
                    ZStack {
                        Circle()
                            .fill(apiTestStatus == .success ? Color.green.opacity(0.2) : Color.red.opacity(0.2))
                            .frame(width: 28, height: 28)

                        Image(systemName: apiTestStatus == .success ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(apiTestStatus == .success ? .green : .red)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(apiTestStatus == .success ? "Connection successful" : "Connection failed")
                            .fontWeight(.medium)

                        if apiTestStatus == .failure && !apiTestError.isEmpty {
                            Text(apiTestError)
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .multilineTextAlignment(.leading)
                        }
                    }

                    Spacer()

                    // Dismiss button
                    Button(action: {
                        apiTestStatus = .none
                        apiTestError = ""
                    }) {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.secondary)
                            .padding(6)
                            .background(Circle().fill(Color.gray.opacity(0.1)))
                    }
                    .buttonStyle(PlainButtonStyle())
                    .modifier(HoverEffectModifier())
                }
                .padding(.vertical, DesignSystem.Spacing.small.rawValue)
                .padding(.horizontal, DesignSystem.Spacing.medium.rawValue)
                .background(
                    RoundedRectangle(cornerRadius: DesignSystem.Radius.large.rawValue)
                        .fill(apiTestStatus == .success
                              ? Color.green.opacity(0.1)
                              : Color.red.opacity(0.1))
                        .overlay(
                            RoundedRectangle(cornerRadius: DesignSystem.Radius.large.rawValue)
                                .stroke(apiTestStatus == .success
                                        ? Color.green.opacity(0.2)
                                        : Color.red.opacity(0.2),
                                        lineWidth: 1)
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
