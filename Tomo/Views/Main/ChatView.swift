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
            chatBackground
                .ignoresSafeArea()

            VStack(spacing: 0) {
                topBarContainer

                ScrollViewReader { scrollProxy in
                    TransparentScrollView {
                        if viewModel.messages.isEmpty {
                            ChatEmptyStateView()
                        } else {
                            messageList(scrollProxy: scrollProxy)
                        }
                    }
                }

                ChatInputView(viewModel: viewModel)
                    .environmentObject(appState)
                    .padding(.bottom, DesignSystem.Spacing.base.rawValue)
                    .padding(.horizontal, DesignSystem.Spacing.base.rawValue)
                    .animation(.easeInOut(duration: DesignSystem.Duration.standard.rawValue), value: viewModel.isProcessing)
            }
            .padding(.top, hideTrafficLights ? 0 : DesignSystem.Spacing.xs.value)
            .animation(.easeInOut(duration: DesignSystem.Duration.standard.rawValue), value: appState.searchService.isSearchVisible)
            .animation(.easeInOut(duration: DesignSystem.Duration.standard.rawValue), value: personaManager.selectedPersona?.id)
        }
        .onDrop(of: [UTType.item.identifier], isTargeted: $isWindowDropTargeted) { providers, _ in
            handleWindowDrop(providers: providers)
        }
        .overlay(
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
                if personaManager.selectedPersona != nil {
                    personaManager.clearSelection()
                    return .handled
                }
            }
            return .ignored
        })
        .onAppear {
            self.hideTrafficLights = UserDefaults.standard.object(forKey: AppConfig.hideTrafficLightButtonsKey) as? Bool ?? false
            disableFrostedGlass = AppConfig.isFrostedGlassDisabled
        }
        .onReceive(NotificationCenter.default.publisher(for: .windowSettingsChanged)) { _ in
            self.hideTrafficLights = UserDefaults.standard.object(forKey: AppConfig.hideTrafficLightButtonsKey) as? Bool ?? false
        }
        .onReceive(NotificationCenter.default.publisher(for: .opacitySettingsChanged)) { _ in
            disableFrostedGlass = AppConfig.isFrostedGlassDisabled
        }
    }

    @ViewBuilder
    private var topBarContainer: some View {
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
            .frame(height: 42)
            .transition(.asymmetric(
                insertion: .move(edge: .top).combined(with: .opacity),
                removal: .move(edge: .top).combined(with: .opacity)
            ))
        }
    }

    @ViewBuilder
    private func messageList(scrollProxy: ScrollViewProxy) -> some View {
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
        .onChange(of: viewModel.messages.count) { _, _ in
            if let lastMessage = viewModel.messages.last {
                if lastMessage.id != lastMessageId {
                    lastMessageId = lastMessage.id
                    withAnimation(.easeInOut(duration: DesignSystem.Duration.standard.rawValue)) {
                        scrollProxy.scrollTo("bottomAnchor", anchor: .bottom)
                    }
                }
            }
        }
        .onAppear {
            if !viewModel.messages.isEmpty {
                DispatchQueue.main.async {
                    withAnimation(.easeInOut(duration: DesignSystem.Duration.standard.rawValue)) {
                        scrollProxy.scrollTo("bottomAnchor", anchor: .bottom)
                    }
                }
            }
        }
        .background(SearchScrollHandler.handleScrollToMatch(scrollProxy: scrollProxy))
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

#Preview {
    ChatView(viewModel: ChatViewModel())
        .environmentObject(AppState.shared)
        .environmentObject(PersonaManager.shared)
}
