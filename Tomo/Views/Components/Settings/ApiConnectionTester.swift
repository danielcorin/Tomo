import SwiftOpenAI
import SwiftUI

struct ApiConnectionTester: View {
    // Configuration parameters - can be bindings or direct values
    private let apiKeyBinding: Binding<String>?
    private let baseURLBinding: Binding<String>?
    private let modelBinding: Binding<String>?
    private let apiKeyValue: String?
    private let baseURLValue: String?
    private let modelValue: String?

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

    // Computed properties to get current values
    private var apiKey: String {
        apiKeyBinding?.wrappedValue ?? apiKeyValue ?? ""
    }

    private var baseURL: String {
        baseURLBinding?.wrappedValue ?? baseURLValue ?? ""
    }

    private var model: String {
        modelBinding?.wrappedValue ?? modelValue ?? ""
    }

    // Initializer for bindings (existing behavior)
    init(apiKey: Binding<String>, baseURL: Binding<String>, model: Binding<String>) {
        apiKeyBinding = apiKey
        baseURLBinding = baseURL
        modelBinding = model
        apiKeyValue = nil
        baseURLValue = nil
        modelValue = nil
    }

    // Initializer for direct values (new behavior)
    init(apiKey: String, baseURL: String, model: String) {
        apiKeyBinding = nil
        baseURLBinding = nil
        modelBinding = nil
        apiKeyValue = apiKey
        baseURLValue = baseURL
        modelValue = model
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
                        .fill(DesignSystem.Colors.background)
                        .overlay(
                            RoundedRectangle(cornerRadius: DesignSystem.Radius.base.value)
                                .stroke(DesignSystem.Colors.border, lineWidth: DesignSystem.Layout.defaultStrokeWidth)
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
                HStack(alignment: .center, spacing: DesignSystem.Spacing.xs.value) {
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
                                .fill(DesignSystem.Colors.background)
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

        do {
            // Create temporary service without modifying global state
            let tempService = createTemporaryService()

            // Create a test message
            let testMessage = ChatCompletionParameters.Message(
                role: .user,
                content: .text("hi")
            )

            // Try to make a chat request with the temporary service
            _ = try await tempService.chat(messages: [testMessage])

            // If we reach here, the request was successful
            apiTestStatus = .success
        } catch {
            apiTestStatus = .failure
            apiTestError = error.localizedDescription
        }

        isTestingApi = false
    }

    private func createTemporaryService() -> OpenAIService {
        // Create a temporary OpenAIService instance with the test configuration
        return OpenAIService.createTemporary(
            apiKey: apiKey,
            baseURL: baseURL,
            model: model
        )
    }
}
