import AppKit
import SwiftUI

struct LocalAPISettingsView: View {
    @StateObject private var serverManager = LocalAPIServerManager.shared
    @EnvironmentObject private var providerManager: ProviderConfigurationManager
    @State private var portText = ""
    @State private var validationMessage: String?
    @FocusState private var isPortFocused: Bool

    let contentPadding: CGFloat

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignSystem.Spacing.large.value) {
                FormField(label: "OpenAI-Compatible API", systemImage: "network") {
                    VStack(alignment: .leading, spacing: DesignSystem.Spacing.medium.value) {
                        HStack {
                            Toggle("Enable local API server", isOn: enabledBinding)
                                .labelsHidden()
                                .toggleStyle(SwitchToggleStyle(tint: DesignSystem.Colors.accent))
                                .controlSize(.small)

                            Text("Enable local API server")
                                .font(DesignSystem.Typography.body.value)
                                .foregroundStyle(DesignSystem.Colors.textSecondary)

                            Spacer()
                        }

                        Text("Tomo listens only on this Mac. Requests do not need an API key; any local process can use the credentials saved for configured providers while this is enabled.")
                            .font(DesignSystem.Typography.caption.value)
                            .foregroundStyle(DesignSystem.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(DesignSystem.Spacing.medium.value)
                    .conditionalMaterial(
                        .ultraThickMaterial,
                        in: RoundedRectangle(cornerRadius: DesignSystem.Radius.large.value)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: DesignSystem.Radius.large.value)
                            .stroke(DesignSystem.Colors.border, lineWidth: DesignSystem.Layout.defaultStrokeWidth)
                    )
                }

                FormField(label: "Endpoint", systemImage: "point.3.connected.trianglepath.dotted") {
                    VStack(alignment: .leading, spacing: DesignSystem.Spacing.medium.value) {
                        HStack(spacing: DesignSystem.Spacing.small.value) {
                            Text("Port")
                                .foregroundStyle(DesignSystem.Colors.textSecondary)

                            TextField("8787", text: $portText)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 90)
                                .focused($isPortFocused)
                                .onSubmit(applyPort)

                            Button("Apply") {
                                applyPort()
                            }
                            .buttonStyle(.bordered)

                            Spacer()
                        }

                        if let validationMessage {
                            Text(validationMessage)
                                .font(DesignSystem.Typography.caption.value)
                                .foregroundStyle(.red)
                        }

                        statusRow

                        HStack(spacing: DesignSystem.Spacing.small.value) {
                            Text(endpointURL)
                                .font(.system(.caption, design: .monospaced))
                                .textSelection(.enabled)

                            Spacer()

                            Button {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(endpointURL, forType: .string)
                            } label: {
                                Image(systemName: "doc.on.doc")
                            }
                            .buttonStyle(.borderless)
                            .help("Copy endpoint URL")
                        }
                    }
                    .padding(DesignSystem.Spacing.medium.value)
                    .conditionalMaterial(
                        .ultraThickMaterial,
                        in: RoundedRectangle(cornerRadius: DesignSystem.Radius.large.value)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: DesignSystem.Radius.large.value)
                            .stroke(DesignSystem.Colors.border, lineWidth: DesignSystem.Layout.defaultStrokeWidth)
                    )
                }

                FormField(label: "Models", systemImage: "cpu") {
                    VStack(alignment: .leading, spacing: DesignSystem.Spacing.small.value) {
                        Text("Use model IDs in the form provider/model. Provider names are lowercase with words separated by hyphens; model slashes are preserved.")
                            .font(DesignSystem.Typography.caption.value)
                            .foregroundStyle(DesignSystem.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)

                        if providerManager.localAPIModelIdentifiers().isEmpty {
                            Text("Add a provider and at least one model to expose it here.")
                                .font(DesignSystem.Typography.caption.value)
                                .foregroundStyle(DesignSystem.Colors.textSecondary)
                        } else {
                            ForEach(providerManager.localAPIModelIdentifiers(), id: \.self) { identifier in
                                Text(identifier)
                                    .font(.system(.caption, design: .monospaced))
                                    .textSelection(.enabled)
                            }
                        }

                        Text("Clients may omit Authorization or send any placeholder bearer token.")
                            .font(DesignSystem.Typography.caption.value)
                            .foregroundStyle(DesignSystem.Colors.textSecondary)
                            .padding(.top, DesignSystem.Spacing.small.value)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(DesignSystem.Spacing.medium.value)
                    .conditionalMaterial(
                        .ultraThickMaterial,
                        in: RoundedRectangle(cornerRadius: DesignSystem.Radius.large.value)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: DesignSystem.Radius.large.value)
                            .stroke(DesignSystem.Colors.border, lineWidth: DesignSystem.Layout.defaultStrokeWidth)
                    )
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, contentPadding)
        }
        .onAppear {
            portText = String(serverManager.port)
        }
        .onChange(of: serverManager.port) { _, newPort in
            if !isPortFocused {
                portText = String(newPort)
            }
        }
    }

    private var enabledBinding: Binding<Bool> {
        Binding(
            get: { serverManager.isEnabled },
            set: { enabled in
                guard let port = validatedPort else {
                    validationMessage = "Port must be a number between 1024 and 65535."
                    return
                }
                validationMessage = nil
                serverManager.configure(enabled: enabled, port: port)
            }
        )
    }

    @ViewBuilder
    private var statusRow: some View {
        switch serverManager.status {
        case .stopped:
            Label("Server stopped", systemImage: "circle")
                .foregroundStyle(DesignSystem.Colors.textSecondary)
        case .starting:
            Label("Starting server…", systemImage: "clock")
                .foregroundStyle(.orange)
        case .running:
            Label("Server running", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        case let .failed(message):
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
        }
    }

    private var endpointURL: String {
        "http://localhost:\(serverManager.port)/v1"
    }

    private var validatedPort: Int? {
        let trimmed = portText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let port = Int(trimmed), LocalAPIServerManager.isValidPort(port) else {
            return nil
        }
        return port
    }

    private func applyPort() {
        guard let port = validatedPort else {
            validationMessage = "Port must be a number between 1024 and 65535."
            return
        }

        validationMessage = nil
        isPortFocused = false
        serverManager.configure(enabled: serverManager.isEnabled, port: port)
    }
}
