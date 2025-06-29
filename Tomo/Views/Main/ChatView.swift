//
//  ChatView.swift
//  Tomo
//
//  Created by AI on 4/15/25.
//

import SwiftUI
import UniformTypeIdentifiers

struct ChatView: View {
    @ObservedObject var viewModel: ChatViewModel
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var providerManager: ProviderConfigurationManager
    @EnvironmentObject private var personaManager: PersonaManager
    @State private var lastMessageId: UUID?
    @State private var isWindowDropTargeted = false
    @State private var hideTrafficLights: Bool = UserDefaults.standard.object(forKey: AppConfig.hideTrafficLightButtonsKey) as? Bool ?? false
    @State private var disableFrostedGlass = AppConfig.isFrostedGlassDisabled
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        ZStack {
            // Background that covers the entire view
            chatBackground
                .ignoresSafeArea()

            VStack(spacing: 0) {
                // Top bar container - constant height when search is active or persona is set
                if appState.searchService.isSearchVisible || (personaManager.selectedPersona != nil && !viewModel.messages.isEmpty) {
                    VStack {
                        if appState.searchService.isSearchVisible {
                            SearchBar()
                                .transition(.asymmetric(
                                    insertion: .move(edge: .top).combined(with: .opacity),
                                    removal: .move(edge: .top).combined(with: .opacity)
                                ))
                        } else if let selectedPersona = personaManager.selectedPersona, !viewModel.messages.isEmpty {
                            ActivePersonaIndicator(persona: selectedPersona)
                                .transition(.asymmetric(
                                    insertion: .move(edge: .top).combined(with: .opacity),
                                    removal: .move(edge: .top).combined(with: .opacity)
                                ))
                        }
                    }
                    .padding(.horizontal, DesignSystem.Spacing.base.rawValue)
                    .padding(.vertical, DesignSystem.Spacing.base.rawValue)
                    .frame(height: 42) // Fixed height container
                    .transition(.asymmetric(
                        insertion: .move(edge: .top).combined(with: .opacity),
                        removal: .move(edge: .top).combined(with: .opacity)
                    ))
                }

                // Messages
                ScrollViewReader { scrollProxy in
                    TransparentScrollView {
                        // Empty state placeholder
                        if viewModel.messages.isEmpty {
                            VStack(spacing: DesignSystem.Spacing.large.rawValue) {
                                Spacer()

                                if providerManager.providers.isEmpty {
                                    Image(systemName: "server.rack")
                                        .resizable()
                                        .aspectRatio(contentMode: .fit)
                                        .frame(width: 80, height: 80)
                                        .foregroundColor(DesignSystem.Colors.textSecondary.opacity(DesignSystem.Opacity.medium))

                                    Text("No Provider Configured")
                                        .font(DesignSystem.Typography.title2)
                                        .bold()

                                    Text("Configure a provider to start chatting")
                                        .font(DesignSystem.Typography.body)
                                        .multilineTextAlignment(.center)
                                        .foregroundColor(DesignSystem.Colors.textSecondary)
                                        .padding(.horizontal, DesignSystem.Spacing.standard.rawValue)

                                    Button("Open Provider Settings") {
                                        appState.openSettingsTab("Providers")
                                        openSettings()
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .controlSize(.large)
                                    .keyboardShortcut(",", modifiers: .command)
                                } else {
                                    Image(systemName: "bubble.left.and.bubble.right")
                                        .resizable()
                                        .aspectRatio(contentMode: .fit)
                                        .frame(width: 80, height: 80)
                                        .foregroundColor(DesignSystem.Colors.textSecondary.opacity(DesignSystem.Opacity.medium))

                                    Text("Start a conversation")
                                        .font(DesignSystem.Typography.title2)
                                        .bold()

                                    Text("Type a message to begin chatting")
                                        .font(DesignSystem.Typography.body)
                                        .multilineTextAlignment(.center)
                                        .foregroundColor(DesignSystem.Colors.textSecondary)
                                        .padding(.horizontal, DesignSystem.Spacing.standard.rawValue)

                                    VStack(spacing: DesignSystem.Spacing.medium.rawValue) {
                                        if let selectedProvider = providerManager.selectedProvider {
                                            ProviderModelCard(
                                                provider: selectedProvider,
                                                colorScheme: colorScheme,
                                                onTap: {
                                                    appState.toggleModelSelector()
                                                }
                                            )
                                        }

                                        PersonaInfoCard(
                                            persona: personaManager.selectedPersona,
                                            colorScheme: colorScheme,
                                            onTap: {
                                                appState.showPersonaSelector()
                                            },
                                            onClear: personaManager.selectedPersona != nil ? {
                                                personaManager.clearSelection()
                                            } : nil
                                        )
                                    }
                                    .padding(.horizontal, DesignSystem.Spacing.large.rawValue)
                                }

                                Spacer()
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .padding(DesignSystem.Spacing.standard.rawValue)
                        } else {
                            VStack(spacing: DesignSystem.Spacing.base.rawValue) {
                                ForEach(viewModel.messages) { message in
                                    MessageView(message: message)
                                        .id(message.id)
                                        .environmentObject(viewModel)
                                }
                                Color.clear
                                    .frame(height: 1)
                                    .id("bottomAnchor")
                            }
                            .padding(.horizontal, DesignSystem.Spacing.base.rawValue)
                            .padding(.top, (appState.searchService.isSearchVisible || (personaManager.selectedPersona != nil && !viewModel.messages.isEmpty)) ? DesignSystem.Spacing.small.rawValue : DesignSystem.Spacing.base.rawValue)
                            .padding(.bottom, DesignSystem.Spacing.base.rawValue)
                            .onChange(of: viewModel.messages.count) { oldVal, newVal in
                                if let lastMessage = viewModel.messages.last {
                                    // Only scroll when a new message is added
                                    if lastMessage.id != lastMessageId {
                                        lastMessageId = lastMessage.id
                                        withAnimation(.easeInOut(duration: DesignSystem.Duration.standard.rawValue)) {
                                            scrollProxy.scrollTo("bottomAnchor", anchor: .bottom)
                                        }
                                    }
                                }
                            }
                            // This ensures scroll position is correctly set when view appears
                            .onAppear {
                                if !viewModel.messages.isEmpty {
                                    DispatchQueue.main.async {
                                        withAnimation(.easeInOut(duration: DesignSystem.Duration.standard.rawValue)) {
                                            scrollProxy.scrollTo("bottomAnchor", anchor: .bottom)
                                        }
                                    }
                                }
                            }
                            // Handle scroll to search match
                            .background(SearchScrollHandler.handleScrollToMatch(scrollProxy: scrollProxy))
                        }
                    }
                }

                // Input field
                ChatInputView(viewModel: viewModel)
                    .environmentObject(appState)
                    .padding(.bottom, DesignSystem.Spacing.base.rawValue)
                    .padding(.horizontal, DesignSystem.Spacing.base.rawValue)
                    .animation(.easeInOut(duration: DesignSystem.Duration.standard.rawValue), value: viewModel.isProcessing)
            }
            .padding(.top, hideTrafficLights ? 0 : DesignSystem.Spacing.xs.value)
            .animation(.easeInOut(duration: 0.3), value: appState.searchService.isSearchVisible)
            .animation(.easeInOut(duration: 0.3), value: personaManager.selectedPersona?.id)
        }
        .onDrop(of: [UTType.item.identifier], isTargeted: $isWindowDropTargeted) { providers, _ in
            return handleWindowDrop(providers: providers)
        }
        .overlay(
            // Drop indicator overlay
            isWindowDropTargeted ?
            RoundedRectangle(cornerRadius: DesignSystem.Radius.base.rawValue)
                .stroke(DesignSystem.Colors.info, lineWidth: 3)
                .background(DesignSystem.Colors.info.opacity(0.1))
                .padding(DesignSystem.Spacing.xs.rawValue)
                .allowsHitTesting(false)
            : nil
        )
        .onKeyPress(.escape) {
            if viewModel.isInDeletionConfirmationMode {
                viewModel.cancelDeletionConfirmation()
                return .handled
            }
            return .ignored
        }
        .onKeyPress(keys: ["e"], action: { press in
            if press.modifiers == .command {
                // Clear persona if a persona is set
                if personaManager.selectedPersona != nil {
                    personaManager.clearSelection()
                    return .handled
                }
            }
            return .ignored
        })
        .onAppear {
            // Listen for traffic light setting changes
            self.hideTrafficLights = UserDefaults.standard.object(forKey: AppConfig.hideTrafficLightButtonsKey) as? Bool ?? false
            disableFrostedGlass = AppConfig.isFrostedGlassDisabled
            NotificationCenter.default.addObserver(forName: NSNotification.Name("WindowSettingsChanged"), object: nil, queue: .main) { _ in
                self.hideTrafficLights = UserDefaults.standard.object(forKey: AppConfig.hideTrafficLightButtonsKey) as? Bool ?? false
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("OpacitySettingsChanged"))) { _ in
            disableFrostedGlass = AppConfig.isFrostedGlassDisabled
        }
    }

    private var chatBackground: Color {
        if disableFrostedGlass {
            return colorScheme == .dark ? Color.black : Color.white
        } else {
            return colorScheme == .dark ? Color.black.opacity(0.3) : Color.white.opacity(0.3)
        }
    }

    private func handleWindowDrop(providers: [NSItemProvider]) -> Bool {
        return FilePickerHelper(viewModel: viewModel).handleDrop(providers: providers)
    }


}

struct ProviderModelCard: View {
    let provider: Provider
    let colorScheme: ColorScheme
    let onTap: () -> Void

    @State private var isHovered = false
    @State private var disableFrostedGlass = AppConfig.isFrostedGlassDisabled

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.small.rawValue) {
            HStack {
                Text("Provider:")
                    .foregroundColor(DesignSystem.Colors.textSecondary)
                    .frame(width: 60, alignment: .leading)
                Text(provider.name)
                    .fontWeight(.medium)
                    .foregroundColor(DesignSystem.Colors.textPrimary)
                Spacer()
            }
            .font(DesignSystem.Typography.body)

            if let selectedModel = provider.selectedModel {
                HStack {
                    Text("Model:")
                        .foregroundColor(DesignSystem.Colors.textSecondary)
                        .frame(width: 60, alignment: .leading)
                    Text(selectedModel)
                        .fontWeight(.medium)
                        .foregroundColor(DesignSystem.Colors.textPrimary)
                    Spacer()
                }
                .font(DesignSystem.Typography.body)
            }
        }
        .padding(DesignSystem.Spacing.standard.rawValue)
        .background(
            RoundedRectangle(cornerRadius: DesignSystem.Radius.large.rawValue)
                .fill(backgroundMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DesignSystem.Radius.large.rawValue)
                .stroke(DesignSystem.Colors.textSecondary.opacity(isHovered ? 0.4 : 0.2), lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.2)) {
                isHovered = hovering
            }
            if hovering {
                NSCursor.pointingHand.push()
            } else {
                NSCursor.pop()
            }
        }
        .onTapGesture {
            onTap()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("OpacitySettingsChanged"))) { _ in
            disableFrostedGlass = AppConfig.isFrostedGlassDisabled
        }
    }

    private var backgroundMaterial: AnyShapeStyle {
        if disableFrostedGlass {
            return AnyShapeStyle(colorScheme == .dark ?
                Color.black.opacity(isHovered ? 0.4 : 0.3) :
                Color.white.opacity(isHovered ? 0.9 : 0.8)
            )
        } else {
            return AnyShapeStyle(Material.ultraThinMaterial)
        }
    }
}

struct PersonaInfoCard: View {
    let persona: Persona?
    let colorScheme: ColorScheme
    let onTap: () -> Void
    let onClear: (() -> Void)?

    @State private var isHovered = false
    @State private var isClearButtonHovered = false
    @State private var disableFrostedGlass = AppConfig.isFrostedGlassDisabled

    var body: some View {
        HStack {
            Text("Persona:")
                .foregroundColor(DesignSystem.Colors.textSecondary)
                .frame(width: 60, alignment: .leading)
            Text(persona?.name ?? "None")
                .fontWeight(.medium)
                .foregroundColor(DesignSystem.Colors.textPrimary)
            Spacer()

            if let onClear = onClear, persona != nil {
                Button(action: onClear) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: DesignSystem.Size.iconMedium))
                        .foregroundColor(isClearButtonHovered ? DesignSystem.Colors.textPrimary : DesignSystem.Colors.textSecondary)
                }
                .buttonStyle(.plain)
                .contentShape(Rectangle())
                .onHover { hovering in
                    withAnimation(.easeInOut(duration: 0.15)) {
                        isClearButtonHovered = hovering
                    }
                    if hovering {
                        NSCursor.pointingHand.push()
                    } else {
                        NSCursor.pop()
                    }
                }
                .help("Clear persona")
            }
        }
        .font(DesignSystem.Typography.body)
        .padding(DesignSystem.Spacing.standard.rawValue)
        .background(
            RoundedRectangle(cornerRadius: DesignSystem.Radius.large.rawValue)
                .fill(backgroundMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DesignSystem.Radius.large.rawValue)
                .stroke(DesignSystem.Colors.textSecondary.opacity(isHovered ? 0.4 : 0.2), lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.2)) {
                isHovered = hovering
            }
            if hovering {
                NSCursor.pointingHand.push()
            } else {
                NSCursor.pop()
            }
        }
        .onTapGesture {
            onTap()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("OpacitySettingsChanged"))) { _ in
            disableFrostedGlass = AppConfig.isFrostedGlassDisabled
        }
    }

    private var backgroundMaterial: AnyShapeStyle {
        if disableFrostedGlass {
            return AnyShapeStyle(colorScheme == .dark ?
                Color.black.opacity(isHovered ? 0.4 : 0.3) :
                Color.white.opacity(isHovered ? 0.9 : 0.8)
            )
        } else {
            return AnyShapeStyle(Material.ultraThinMaterial)
        }
    }
}

#Preview {
    ChatView(viewModel: ChatViewModel())
        .environmentObject(AppState.shared)
        .environmentObject(PersonaManager.shared)
}
