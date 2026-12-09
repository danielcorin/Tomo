import AppKit
import Foundation
import KeyboardShortcuts
import Sparkle

@MainActor
final class TomoCLICommandService {
    static let shared = TomoCLICommandService()

    private let providerManager = ProviderConfigurationManager.shared
    private let personaManager = PersonaManager.shared
    private let historyStore = ConversationHistoryStore.shared
    private var updater: SPUUpdater?

    private init() {}

    func configure(updater: SPUUpdater) {
        self.updater = updater
    }

    func responses(for request: TomoRequest) async -> AsyncThrowingStream<TomoResponse, Error> {
        do {
            if request.command == .prompt {
                guard let prompt = request.prompt else {
                    throw CompanionError.invalidArgument("Prompt data is required.")
                }
                let context = try promptContext(prompt)
                let responses = TomoInferenceService.shared.responses(
                    requestID: request.id,
                    prompt: prompt,
                    resolvedModel: context.model,
                    systemPrompt: context.systemPrompt,
                    personaName: context.persona?.name
                )
                guard prompt.saveHistory != false, ConversationHistorySettings.isEnabled else {
                    return responses
                }
                let store = historyStore
                return HeadlessHistoryRecorder.record(
                    responses,
                    run: HeadlessHistoryRecorder.Run(
                        prompt: prompt,
                        systemPrompt: context.systemPrompt,
                        model: context.model.model,
                        personaID: context.persona?.id,
                        personaName: context.persona?.name
                    ),
                    save: { store.saveInBackground($0) }
                )
            }
            if request.command == .historyExport {
                return try historyExport(request)
            }
            let response = try await handle(request)
            return single(response)
        } catch {
            return single(.failure(id: request.id, error: error))
        }
    }

    private func handle(_ request: TomoRequest) async throws -> TomoResponse {
        switch request.command {
        case .status:
            return TomoResponse(id: request.id, success: true, status: status())
        case .version:
            let current = status()
            return TomoResponse(
                id: request.id,
                success: true,
                message: "\(current.appName) \(current.version) (\(current.build))"
            )
        case .show:
            AppState.shared.makeVisible()
            return TomoResponse(
                id: request.id,
                success: true,
                message: "Tomo is visible.",
                status: status()
            )
        case .hide:
            AppState.shared.hide()
            return TomoResponse(id: request.id, success: true, message: "Tomo is hidden.")
        case .toggle:
            AppState.shared.toggleVisibility()
            return TomoResponse(id: request.id, success: true, message: "Tomo visibility toggled.")
        case .quit:
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(100))
                NSApp.terminate(nil)
            }
            return TomoResponse(id: request.id, success: true, message: "Tomo is quitting.")
        case .prompt:
            throw CompanionError.protocolFailure("Headless prompts must use the streaming handler.")
        case .submitToUI:
            return try await submitToUI(request)
        case .providersList:
            return TomoResponse(
                id: request.id,
                success: true,
                providers: providerManager.cliProviderInfos()
            )
        case .providerAdd:
            guard let input = request.provider else {
                throw CompanionError.invalidArgument("Provider data is required.")
            }
            _ = try providerManager.cliAddProvider(input)
            return TomoResponse(
                id: request.id,
                success: true,
                message: "Provider added.",
                providers: providerManager.cliProviderInfos()
            )
        case .providerUpdate:
            guard let input = request.provider else {
                throw CompanionError.invalidArgument("Provider data is required.")
            }
            _ = try providerManager.cliUpdateProvider(input)
            return TomoResponse(
                id: request.id,
                success: true,
                message: "Provider updated.",
                providers: providerManager.cliProviderInfos()
            )
        case .providerRemove:
            try requireForce(request, action: "remove a provider")
            let provider = try providerManager.cliProvider(matching: requiredIdentifier(request))
            try providerManager.deleteProvider(provider)
            return TomoResponse(
                id: request.id,
                success: true,
                message: "Provider '\(provider.name)' removed.",
                providers: providerManager.cliProviderInfos()
            )
        case .providerSelect:
            let provider = try providerManager.cliProvider(matching: requiredIdentifier(request))
            providerManager.selectProvider(provider)
            return TomoResponse(
                id: request.id,
                success: true,
                message: "Selected provider '\(provider.name)'.",
                providers: providerManager.cliProviderInfos()
            )
        case .modelsList:
            return TomoResponse(
                id: request.id,
                success: true,
                models: providerManager.cliModelInfos(query: request.query)
            )
        case .modelAdd:
            guard let input = request.model,
                  let providerQuery = input.provider
            else {
                throw CompanionError.invalidArgument("--provider is required.")
            }
            let model = try nonEmptyModelName(input.model)
            let provider = try providerManager.cliProvider(matching: providerQuery)
            providerManager.addModelToProvider(provider.id, model: model)
            return TomoResponse(
                id: request.id,
                success: true,
                message: "Model '\(model)' added to '\(provider.name)'.",
                models: providerManager.cliModelInfos()
            )
        case .modelRemove:
            try requireForce(request, action: "remove a model")
            guard let input = request.model else {
                throw CompanionError.invalidArgument("Model data is required.")
            }
            let resolved: TomoResolvedModel
            if let providerQuery = input.provider {
                let provider = try providerManager.cliProvider(matching: providerQuery)
                guard provider.models.contains(input.model) else {
                    throw CompanionError.invalidArgument(
                        "Model '\(input.model)' is not configured for '\(provider.name)'."
                    )
                }
                let fullID = providerManager.cliModelInfos().first {
                    $0.providerID == provider.id.uuidString.lowercased() && $0.name == input.model
                }?.id
                guard let fullID else {
                    throw CompanionError.protocolFailure("The configured model could not be resolved.")
                }
                resolved = try providerManager.cliResolvedModel(fullID)
            } else {
                resolved = try providerManager.cliResolvedModel(input.model)
            }
            providerManager.removeModelFromProvider(resolved.provider.id, model: resolved.model)
            return TomoResponse(
                id: request.id,
                success: true,
                message: "Model '\(resolved.model)' removed from '\(resolved.provider.name)'.",
                models: providerManager.cliModelInfos()
            )
        case .modelSelect:
            let resolved = try providerManager.cliSelectModel(requiredIdentifier(request))
            return TomoResponse(
                id: request.id,
                success: true,
                message: "Selected model '\(resolved.identifier)'.",
                models: providerManager.cliModelInfos()
            )
        case .personasList:
            return TomoResponse(
                id: request.id,
                success: true,
                personas: personaManager.cliPersonaInfos()
            )
        case .personaShow:
            let persona = try personaManager.cliPersona(matching: requiredIdentifier(request))
            return TomoResponse(
                id: request.id,
                success: true,
                personas: personaManager.cliPersonaInfos().filter { $0.id == persona.id.uuidString.lowercased() }
            )
        case .personaCreate:
            guard let input = request.persona else {
                throw CompanionError.invalidArgument("Persona data is required.")
            }
            let persona = try personaManager.cliCreatePersona(input)
            return TomoResponse(
                id: request.id,
                success: true,
                message: "Persona '\(persona.name)' created.",
                personas: personaManager.cliPersonaInfos()
            )
        case .personaUpdate:
            guard let input = request.persona else {
                throw CompanionError.invalidArgument("Persona data is required.")
            }
            let persona = try personaManager.cliUpdatePersona(input)
            return TomoResponse(
                id: request.id,
                success: true,
                message: "Persona '\(persona.name)' updated.",
                personas: personaManager.cliPersonaInfos()
            )
        case .personaRemove:
            try requireForce(request, action: "remove a persona")
            let persona = try personaManager.cliPersona(matching: requiredIdentifier(request))
            personaManager.deletePersona(persona)
            return TomoResponse(
                id: request.id,
                success: true,
                message: "Persona '\(persona.name)' removed.",
                personas: personaManager.cliPersonaInfos()
            )
        case .personaSelect:
            let persona = try personaManager.cliPersona(matching: requiredIdentifier(request))
            personaManager.selectPersona(persona)
            return TomoResponse(
                id: request.id,
                success: true,
                message: "Selected persona '\(persona.name)'.",
                personas: personaManager.cliPersonaInfos()
            )
        case .personaClear:
            personaManager.clearSelection()
            return TomoResponse(
                id: request.id,
                success: true,
                message: "Persona selection cleared.",
                personas: personaManager.cliPersonaInfos()
            )
        case .chatStatus:
            return TomoResponse(id: request.id, success: true, chat: chatInfo())
        case .chatLast:
            var info = chatInfo()
            if let requestedRole = request.value?.lowercased() {
                guard ["user", "assistant", "system"].contains(requestedRole) else {
                    throw CompanionError.invalidArgument(
                        "Role must be user, assistant, or system."
                    )
                }
                info.messages = info.messages.filter { $0.role == requestedRole }
            }
            guard let last = info.messages.last else {
                throw CompanionError.invalidArgument("No matching chat message was found.")
            }
            info.messages = [last]
            return TomoResponse(id: request.id, success: true, chat: info)
        case .chatSearch:
            let query = try requiredValue(request, label: "Search query")
            var info = chatInfo()
            info.messages = info.messages.filter {
                $0.content.localizedCaseInsensitiveContains(query)
            }
            return TomoResponse(id: request.id, success: true, chat: info)
        case .chatClear:
            try requireForce(request, action: "clear the chat")
            await AppState.shared.chatAppState.chatViewModel.stopStreamingAndClear()
            return TomoResponse(
                id: request.id,
                success: true,
                message: "Chat cleared.",
                chat: chatInfo()
            )
        case .chatStop:
            await AppState.shared.chatAppState.chatViewModel.truncateResponseAndWait()
            return TomoResponse(
                id: request.id,
                success: true,
                message: "Streaming stopped.",
                chat: chatInfo()
            )
        case .chatRegenerate:
            let viewModel = AppState.shared.chatAppState.chatViewModel
            let target: Message?
            if let identifier = request.identifier {
                guard let id = UUID(uuidString: identifier) else {
                    throw CompanionError.invalidArgument("Message ID must be a UUID.")
                }
                target = viewModel.messages.first { $0.id == id && $0.role == .assistant }
            } else {
                target = viewModel.messages.last(where: { $0.role == .assistant })
            }
            guard let target else {
                throw CompanionError.invalidArgument("There is no assistant message to regenerate.")
            }
            viewModel.regenerateResponse(forMessageId: target.id)
            return TomoResponse(id: request.id, success: true, message: "Regenerating response.")
        case .chatDelete:
            try requireForce(request, action: "delete a message pair")
            let identifier = try requiredIdentifier(request)
            guard let id = UUID(uuidString: identifier) else {
                throw CompanionError.invalidArgument("Message ID must be a UUID.")
            }
            let viewModel = AppState.shared.chatAppState.chatViewModel
            guard viewModel.deleteMessagePairImmediately(messageId: id) else {
                throw CompanionError.invalidArgument("Message '\(identifier)' was not found.")
            }
            return TomoResponse(
                id: request.id,
                success: true,
                message: "Message pair deleted.",
                chat: chatInfo()
            )
        case .chatDeleteLast:
            try requireForce(request, action: "delete the last message pair")
            let viewModel = AppState.shared.chatAppState.chatViewModel
            guard !viewModel.messages.isEmpty else {
                throw CompanionError.invalidArgument("The chat is empty.")
            }
            viewModel.deleteLastMessagePairImmediately()
            return TomoResponse(
                id: request.id,
                success: true,
                message: "Last message pair deleted.",
                chat: chatInfo()
            )
        case .chatExport:
            _ = try requiredValue(request.path, label: "Export path")
            let viewModel = AppState.shared.chatAppState.chatViewModel
            let stagedURL = try await ChatExportService.shared.stageChatExport(
                messages: viewModel.messages,
                modelName: viewModel.selectedModelName
            )
            return TomoResponse(
                id: request.id,
                success: true,
                message: "Chat export ready.",
                chatExport: TomoChatExportInfo(stagingPath: stagedURL.path)
            )
        case .historyList:
            let query = request.history ?? TomoHistoryQuery()
            prepareHistoryRead()
            let currentID = currentConversationID
            let conversations = try historyStore.list(query).map { summary in
                var summary = summary
                summary.isCurrent = summary.id == currentID
                return summary
            }
            return TomoResponse(id: request.id, success: true, conversations: conversations)
        case .historyShow:
            prepareHistoryRead()
            let token = request.history?.identifiers.first ?? "last"
            var conversation = try historyStore.conversation(
                id: try historyStore.resolveIdentifier(token)
            )
            conversation.summary.isCurrent = conversation.summary.id == currentConversationID
            return TomoResponse(id: request.id, success: true, conversation: conversation)
        case .historySearch:
            guard let query = request.history, query.text != nil else {
                throw CompanionError.invalidArgument("A search query is required.")
            }
            prepareHistoryRead()
            return TomoResponse(
                id: request.id,
                success: true,
                historyMatches: try historyStore.search(query)
            )
        case .historyExport:
            throw CompanionError.protocolFailure("History exports must use the streaming handler.")
        case .historyDelete:
            try requireForce(request, action: "delete conversations from history")
            let tokens = request.history?.identifiers ?? []
            guard !tokens.isEmpty else {
                throw CompanionError.invalidArgument("At least one conversation ID is required.")
            }
            prepareHistoryRead()
            var seen = Set<String>()
            let identifiers = try tokens.map { try historyStore.resolveIdentifier($0) }
                .filter { seen.insert($0).inserted }
            let deleted = try historyStore.deleteConversations(identifiers)
            return TomoResponse(
                id: request.id,
                success: true,
                message: deleted == 1 ? "Deleted 1 conversation." : "Deleted \(deleted) conversations."
            )
        case .configList:
            return TomoResponse(id: request.id, success: true, settings: try settings())
        case .configGet:
            let key = try requiredConfiguration(request).key
            return TomoResponse(
                id: request.id,
                success: true,
                settings: [try setting(key)]
            )
        case .configSet:
            let input = try requiredConfiguration(request)
            guard let value = input.value else {
                throw CompanionError.invalidArgument("A configuration value is required.")
            }
            try setSetting(input.key, value: value)
            return TomoResponse(
                id: request.id,
                success: true,
                message: "Configuration updated.",
                settings: [try setting(input.key)]
            )
        case .configReset:
            let input = try requiredConfiguration(request)
            try resetSetting(input.key)
            return TomoResponse(
                id: request.id,
                success: true,
                message: "Configuration reset.",
                settings: [try setting(input.key)]
            )
        case .serverStatus:
            return TomoResponse(id: request.id, success: true, server: serverInfo())
        case .serverStart:
            let manager = LocalAPIServerManager.shared
            let port = request.port ?? manager.port
            guard LocalAPIServerManager.isValidPort(port) else {
                throw CompanionError.invalidArgument("Port must be between 1024 and 65535.")
            }
            manager.configure(enabled: true, port: port)
            return TomoResponse(
                id: request.id,
                success: true,
                message: "Local API server is starting.",
                server: serverInfo()
            )
        case .serverStop:
            let manager = LocalAPIServerManager.shared
            manager.configure(enabled: false, port: manager.port)
            return TomoResponse(
                id: request.id,
                success: true,
                message: "Local API server stopped.",
                server: serverInfo()
            )
        case .capture:
            return try capture(request)
        case .windowMove:
            let position = try requiredValue(request, label: "Window position")
            try AppState.shared.moveWindow(to: position)
            return TomoResponse(id: request.id, success: true, message: "Window moved \(position).")
        case .settingsOpen:
            let validTabs = [
                "Providers", "API", "UI", "Personas", "Hotkeys", "Accessibility", "Updates",
            ]
            let requestedTab = request.value ?? "Providers"
            guard let tab = validTabs.first(where: {
                $0.caseInsensitiveCompare(requestedTab) == .orderedSame
            }) else {
                throw CompanionError.invalidArgument(
                    "Unknown settings tab '\(requestedTab)'."
                )
            }
            guard AppWindowCommands.openSettings(tab: tab) else {
                throw CompanionError.unavailable("Tomo could not open Settings.")
            }
            return TomoResponse(id: request.id, success: true, message: "Settings opened.")
        case .aboutOpen:
            guard AppWindowCommands.openAbout() else {
                throw CompanionError.unavailable("Tomo could not open About Tomo.")
            }
            return TomoResponse(id: request.id, success: true, message: "About Tomo opened.")
        case .updatesCheck:
            guard let updater else {
                throw CompanionError.unavailable("The update service is unavailable.")
            }
            guard updater.canCheckForUpdates else {
                throw CompanionError.unavailable("Tomo cannot check for updates yet.")
            }
            updater.checkForUpdates()
            return TomoResponse(id: request.id, success: true, message: "Checking for updates.")
        case .hotkeysList:
            return TomoResponse(id: request.id, success: true, hotkeys: hotkeyInfos())
        case .hotkeySet:
            guard let input = request.hotkey, let rawShortcut = input.shortcut else {
                throw CompanionError.invalidArgument("A hotkey name and shortcut are required.")
            }
            let name = try hotkeyName(input.name)
            KeyboardShortcuts.setShortcut(try parseShortcut(rawShortcut), for: name)
            return TomoResponse(
                id: request.id,
                success: true,
                message: "Hotkey updated.",
                hotkeys: hotkeyInfos()
            )
        case .hotkeyClear:
            guard let input = request.hotkey else {
                throw CompanionError.invalidArgument("A hotkey name is required.")
            }
            KeyboardShortcuts.setShortcut(nil, for: try hotkeyName(input.name))
            return TomoResponse(
                id: request.id,
                success: true,
                message: "Hotkey cleared.",
                hotkeys: hotkeyInfos()
            )
        case .hotkeyReset:
            guard let input = request.hotkey else {
                throw CompanionError.invalidArgument("A hotkey name is required.")
            }
            let name = try hotkeyName(input.name)
            KeyboardShortcuts.setShortcut(defaultShortcut(input.name), for: name)
            return TomoResponse(
                id: request.id,
                success: true,
                message: "Hotkey reset.",
                hotkeys: hotkeyInfos()
            )
        }
    }

    private func submitToUI(_ request: TomoRequest) async throws -> TomoResponse {
        guard let prompt = request.prompt else {
            throw CompanionError.invalidArgument("Prompt data is required.")
        }
        let viewModel = AppState.shared.chatAppState.chatViewModel
        if viewModel.isProcessing {
            throw CompanionError.unavailable("Tomo is already streaming a response.")
        }
        let context = try promptContext(prompt)
        guard !context.model.configuration.apiKey.isEmpty else {
            throw CompanionError.invalidArgument(
                "Provider '\(context.model.provider.name)' does not have an API key configured."
            )
        }
        let images = try prompt.attachments.map { attachment -> (NSImage, String) in
            guard attachment.mediaType.lowercased().hasPrefix("image/"),
                  let image = NSImage(data: attachment.data), image.isValid
            else {
                throw CompanionError.invalidArgument(
                    "Attachment '\(attachment.name)' is not a valid image."
                )
            }
            return (image, attachment.name)
        }
        viewModel.newMessageText = prompt.text
        for (image, fileName) in images {
            viewModel.addImage(image, fileName: fileName)
        }
        let service = OpenAIService.createTemporary(
            apiKey: context.model.configuration.apiKey,
            baseURL: context.model.provider.baseURL,
            model: context.model.model,
            effort: context.model.provider.effort(for: context.model.model)
        )
        if prompt.newChat {
            await viewModel.stopStreamingAndClear()
        }
        viewModel.sendExternalMessage(
            text: prompt.text,
            images: images,
            overrides: ChatRequestOverrides(
            service: service,
            modelName: context.model.model,
            systemPrompt: context.systemPrompt,
            personaID: context.persona?.id
            )
        )
        AppState.shared.makeVisible()
        return TomoResponse(
            id: request.id,
            success: true,
            message: "Prompt submitted to Tomo.",
            chat: chatInfo()
        )
    }

    private func promptContext(_ prompt: TomoPromptInput) throws ->
        (model: TomoResolvedModel, persona: Persona?, systemPrompt: String)
    {
        let resolvedModel = try providerManager.cliResolvedModel(prompt.model)
        let persona: Persona?
        if prompt.noPersona {
            persona = nil
        } else if let identifier = prompt.persona {
            persona = try personaManager.cliPersona(matching: identifier)
        } else {
            persona = personaManager.selectedPersona
        }
        let systemPrompt = [persona?.prompt, prompt.systemPrompt]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n\n")
        return (resolvedModel, persona, systemPrompt)
    }

    private func status() -> TomoStatus {
        let version = Bundle.main.object(
            forInfoDictionaryKey: "CFBundleShortVersionString"
        ) as? String ?? "unknown"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "unknown"
        let isVisible = NSApp.windows.contains { $0.isVisible && $0.title == "Tomo" }
        return TomoStatus(
            appName: "Tomo",
            version: version,
            build: build,
            processIdentifier: ProcessInfo.processInfo.processIdentifier,
            isFrontmost: NSApp.isActive,
            isVisible: isVisible,
            selectedModel: try? providerManager.cliResolvedModel(nil).identifier,
            selectedPersona: personaManager.selectedPersona?.name,
            isProcessing: AppState.shared.chatAppState.chatViewModel.isProcessing
        )
    }

    private func chatInfo() -> TomoChatInfo {
        let viewModel = AppState.shared.chatAppState.chatViewModel
        let messages = viewModel.messages.map { message in
            let role: String
            switch message.role {
            case .user: role = "user"
            case .assistant: role = "assistant"
            case .system: role = "system"
            }
            return TomoMessageInfo(
                id: message.id.uuidString.lowercased(),
                role: role,
                content: message.content,
                timestamp: message.timestamp,
                imageCount: message.images.count,
                textAttachmentCount: message.texts.count,
                model: message.modelName.isEmpty ? nil : message.modelName,
                personaID: message.personaId?.uuidString.lowercased(),
                wasTruncated: message.wasTruncated,
                error: message.error
            )
        }
        return TomoChatInfo(
            messages: messages,
            isProcessing: viewModel.isProcessing,
            draft: viewModel.newMessageText,
            pendingImageCount: viewModel.selectedImageAttachments.count,
            pendingTextAttachmentCount: viewModel.selectedTexts.count
        )
    }

    private func capture(_ request: TomoRequest) throws -> TomoResponse {
        let kind = try requiredValue(request, label: "Capture type").lowercased()
        switch kind {
        case "text":
            AppState.shared.chatAppState.captureSelectedText()
        case "window":
            NotificationCenter.default.post(name: .captureWindow, object: nil)
        case "area", "interactive":
            NotificationCenter.default.post(name: .captureInteractive, object: nil)
        case "screen", "full-screen", "fullscreen":
            NotificationCenter.default.post(name: .captureFullScreen, object: nil)
        default:
            throw CompanionError.invalidArgument(
                "Capture type must be text, window, area, or screen."
            )
        }
        return TomoResponse(id: request.id, success: true, message: "Capture started.")
    }

    private func serverInfo() -> TomoServerInfo {
        let manager = LocalAPIServerManager.shared
        let state: String
        let error: String?
        switch manager.status {
        case .stopped:
            state = "stopped"
            error = nil
        case .starting:
            state = "starting"
            error = nil
        case .running:
            state = "running"
            error = nil
        case let .failed(message):
            state = "failed"
            error = message
        }
        return TomoServerInfo(
            enabled: manager.isEnabled,
            port: manager.port,
            state: state,
            error: error,
            baseURL: "http://127.0.0.1:\(manager.port)/v1"
        )
    }

    private var settingKeys: [String] {
        [
            "hide-input-buttons",
            "hide-traffic-lights",
            "window-hover",
            "window-transparency",
            "follow-between-spaces",
            "launch-at-login",
            "hide-menu-bar-icon",
            "hide-dock-icon",
            "highlight-theme",
            "local-api-enabled",
            "local-api-port",
            "automatically-checks-for-updates",
            "automatically-downloads-updates",
            "history-enabled",
        ]
    }

    private func settings() throws -> [TomoSettingInfo] {
        try settingKeys.map(setting)
    }

    private func setting(_ rawKey: String) throws -> TomoSettingInfo {
        let key = normalizedSettingKey(rawKey)
        let defaults = UserDefaults.standard
        switch key {
        case "hide-input-buttons":
            return booleanSetting(key, defaults.bool(forKey: "hideInputButtons"))
        case "hide-traffic-lights":
            return booleanSetting(key, defaults.bool(forKey: AppConfig.hideTrafficLightButtonsKey))
        case "window-hover":
            return booleanSetting(key, defaults.bool(forKey: AppConfig.enableWindowHoverKey))
        case "window-transparency":
            return booleanSetting(key, !defaults.bool(forKey: AppConfig.disableFrostedGlassKey))
        case "follow-between-spaces":
            return booleanSetting(key, defaults.bool(forKey: AppConfig.followBetweenSpacesKey))
        case "launch-at-login":
            return booleanSetting(key, LaunchAtLoginManager.shared.isEnabled)
        case "hide-menu-bar-icon":
            return booleanSetting(key, defaults.bool(forKey: AppConfig.hideMenuBarIconKey))
        case "hide-dock-icon":
            return booleanSetting(key, defaults.bool(forKey: AppConfig.hideDockIconKey))
        case "highlight-theme":
            return TomoSettingInfo(
                key: key,
                value: defaults.string(forKey: AppConfig.highlightThemeKey) ?? AppConfig.defaultHighlightTheme,
                valueType: "string",
                allowedValues: highlightThemes
            )
        case "local-api-enabled":
            return booleanSetting(key, LocalAPIServerManager.shared.isEnabled)
        case "local-api-port":
            return TomoSettingInfo(
                key: key,
                value: String(LocalAPIServerManager.shared.port),
                valueType: "integer",
                allowedValues: nil
            )
        case "automatically-checks-for-updates":
            guard let updater else {
                throw CompanionError.unavailable("The update service is unavailable.")
            }
            return booleanSetting(key, updater.automaticallyChecksForUpdates)
        case "automatically-downloads-updates":
            guard let updater else {
                throw CompanionError.unavailable("The update service is unavailable.")
            }
            return booleanSetting(key, updater.automaticallyDownloadsUpdates)
        case "history-enabled":
            return booleanSetting(key, ConversationHistorySettings.isEnabled)
        default:
            throw CompanionError.invalidArgument(
                "Unknown configuration key '\(rawKey)'. Run 'tomo config list'."
            )
        }
    }

    private func setSetting(_ rawKey: String, value: String) throws {
        let key = normalizedSettingKey(rawKey)
        let defaults = UserDefaults.standard
        switch key {
        case "hide-input-buttons":
            defaults.set(try parseBoolean(value), forKey: "hideInputButtons")
            NotificationCenter.default.post(name: .inputSettingsChanged, object: nil)
        case "hide-traffic-lights":
            defaults.set(try parseBoolean(value), forKey: AppConfig.hideTrafficLightButtonsKey)
            NotificationCenter.default.post(name: .windowSettingsChanged, object: nil)
        case "window-hover":
            defaults.set(try parseBoolean(value), forKey: AppConfig.enableWindowHoverKey)
            NotificationCenter.default.post(name: .windowSettingsChanged, object: nil)
        case "window-transparency":
            defaults.set(!(try parseBoolean(value)), forKey: AppConfig.disableFrostedGlassKey)
            NotificationCenter.default.post(name: .opacitySettingsChanged, object: nil)
        case "follow-between-spaces":
            defaults.set(try parseBoolean(value), forKey: AppConfig.followBetweenSpacesKey)
            NotificationCenter.default.post(name: .windowSettingsChanged, object: nil)
        case "launch-at-login":
            LaunchAtLoginManager.shared.isEnabled = try parseBoolean(value)
        case "hide-menu-bar-icon":
            defaults.set(try parseBoolean(value), forKey: AppConfig.hideMenuBarIconKey)
            NotificationCenter.default.post(name: .menuBarSettingsChanged, object: nil)
        case "hide-dock-icon":
            defaults.set(try parseBoolean(value), forKey: AppConfig.hideDockIconKey)
            NotificationCenter.default.post(name: .dockSettingsChanged, object: nil)
        case "highlight-theme":
            guard highlightThemes.contains(value) else {
                throw CompanionError.invalidArgument(
                    "Highlight theme must be one of: \(highlightThemes.joined(separator: ", "))."
                )
            }
            defaults.set(value, forKey: AppConfig.highlightThemeKey)
            NotificationCenter.default.post(name: .highlightThemeChanged, object: nil)
        case "local-api-enabled":
            let manager = LocalAPIServerManager.shared
            manager.configure(enabled: try parseBoolean(value), port: manager.port)
        case "local-api-port":
            guard let port = Int(value), LocalAPIServerManager.isValidPort(port) else {
                throw CompanionError.invalidArgument("Port must be between 1024 and 65535.")
            }
            let manager = LocalAPIServerManager.shared
            manager.configure(enabled: manager.isEnabled, port: port)
        case "automatically-checks-for-updates":
            guard let updater else {
                throw CompanionError.unavailable("The update service is unavailable.")
            }
            updater.automaticallyChecksForUpdates = try parseBoolean(value)
        case "automatically-downloads-updates":
            guard let updater else {
                throw CompanionError.unavailable("The update service is unavailable.")
            }
            updater.automaticallyDownloadsUpdates = try parseBoolean(value)
        case "history-enabled":
            defaults.set(try parseBoolean(value), forKey: ConversationHistorySettings.enabledKey)
        default:
            _ = try setting(key)
        }
    }

    private func resetSetting(_ rawKey: String) throws {
        let key = normalizedSettingKey(rawKey)
        let defaultValue: String
        switch key {
        case "window-transparency": defaultValue = "true"
        case "highlight-theme": defaultValue = AppConfig.defaultHighlightTheme
        case "local-api-port": defaultValue = String(AppConfig.defaultLocalAPIPort)
        case "automatically-checks-for-updates", "history-enabled": defaultValue = "true"
        default: defaultValue = "false"
        }
        try setSetting(key, value: defaultValue)
    }

    private var highlightThemes: [String] {
        [
            "atom-one", "github", "gradient", "kimbie", "panda-syntax", "paraiso",
            "solarized", "stackoverflow", "tokyo-night", "tomorrow",
        ]
    }

    private func booleanSetting(_ key: String, _ value: Bool) -> TomoSettingInfo {
        TomoSettingInfo(
            key: key,
            value: value ? "true" : "false",
            valueType: "boolean",
            allowedValues: ["true", "false"]
        )
    }

    private func parseBoolean(_ raw: String) throws -> Bool {
        switch raw.lowercased() {
        case "true", "yes", "1", "on": return true
        case "false", "no", "0", "off": return false
        default:
            throw CompanionError.invalidArgument("Boolean value must be true or false.")
        }
    }

    private func normalizedSettingKey(_ key: String) -> String {
        key.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private func hotkeyInfos() -> [TomoHotkeyInfo] {
        hotkeyNames.map { item in
            TomoHotkeyInfo(
                name: item.name,
                shortcut: KeyboardShortcuts.getShortcut(for: item.value).flatMap(formatShortcut)
            )
        }
    }

    private var hotkeyNames: [(name: String, value: KeyboardShortcuts.Name)] {
        [
            ("toggle-app", .toggleApp),
            ("capture-text", .captureSelectedText),
            ("capture-window", .captureWindow),
            ("capture-area", .captureInteractive),
            ("capture-screen", .captureFullScreen),
            ("move-left", .moveWindowLeft),
            ("move-right", .moveWindowRight),
            ("move-top", .moveWindowTop),
            ("move-bottom", .moveWindowBottom),
        ]
    }

    private func hotkeyName(_ raw: String) throws -> KeyboardShortcuts.Name {
        guard let match = hotkeyNames.first(where: {
            $0.name.caseInsensitiveCompare(raw) == .orderedSame
        }) else {
            throw CompanionError.invalidArgument(
                "Unknown hotkey '\(raw)'. Run 'tomo hotkeys list'."
            )
        }
        return match.value
    }

    private func parseShortcut(_ raw: String) throws -> KeyboardShortcuts.Shortcut {
        let parts = raw.lowercased().split(separator: "+").map(String.init)
        guard let keyName = parts.last, let key = shortcutKey(keyName) else {
            throw CompanionError.invalidArgument(
                "Shortcut must look like control+option+space."
            )
        }
        var modifiers: NSEvent.ModifierFlags = []
        for modifier in parts.dropLast() {
            switch modifier {
            case "command", "cmd": modifiers.insert(.command)
            case "control", "ctrl": modifiers.insert(.control)
            case "option", "opt", "alt": modifiers.insert(.option)
            case "shift": modifiers.insert(.shift)
            case "function", "fn": modifiers.insert(.function)
            default:
                throw CompanionError.invalidArgument("Unknown shortcut modifier '\(modifier)'.")
            }
        }
        guard !modifiers.isEmpty else {
            throw CompanionError.invalidArgument("A global hotkey must include a modifier.")
        }
        return KeyboardShortcuts.Shortcut(key, modifiers: modifiers)
    }

    private func formatShortcut(_ shortcut: KeyboardShortcuts.Shortcut) -> String? {
        guard let key = shortcut.key, let keyName = shortcutKeyName(key) else { return nil }
        var parts: [String] = []
        if shortcut.modifiers.contains(.control) { parts.append("control") }
        if shortcut.modifiers.contains(.option) { parts.append("option") }
        if shortcut.modifiers.contains(.shift) { parts.append("shift") }
        if shortcut.modifiers.contains(.command) { parts.append("command") }
        if shortcut.modifiers.contains(.function) { parts.append("function") }
        parts.append(keyName)
        return parts.joined(separator: "+")
    }

    private func shortcutKey(_ name: String) -> KeyboardShortcuts.Key? {
        let named: [String: KeyboardShortcuts.Key] = [
            "space": .space, "return": .return, "enter": .return, "tab": .tab,
            "escape": .escape, "left": .leftArrow, "right": .rightArrow,
            "up": .upArrow, "down": .downArrow, "delete": .delete,
            "backslash": .backslash, "backtick": .backtick, "comma": .comma,
            "equal": .equal, "minus": .minus, "period": .period, "quote": .quote,
            "semicolon": .semicolon, "slash": .slash,
            "left-bracket": .leftBracket, "right-bracket": .rightBracket,
            "page-up": .pageUp, "page-down": .pageDown, "home": .home, "end": .end,
            "delete-forward": .deleteForward, "help": .help, "mute": .mute,
            "volume-up": .volumeUp, "volume-down": .volumeDown,
            "keypad-0": .keypad0, "keypad-1": .keypad1, "keypad-2": .keypad2,
            "keypad-3": .keypad3, "keypad-4": .keypad4, "keypad-5": .keypad5,
            "keypad-6": .keypad6, "keypad-7": .keypad7, "keypad-8": .keypad8,
            "keypad-9": .keypad9, "keypad-clear": .keypadClear,
            "keypad-decimal": .keypadDecimal, "keypad-divide": .keypadDivide,
            "keypad-enter": .keypadEnter, "keypad-equals": .keypadEquals,
            "keypad-minus": .keypadMinus, "keypad-multiply": .keypadMultiply,
            "keypad-plus": .keypadPlus,
            "f1": .f1, "f2": .f2, "f3": .f3, "f4": .f4, "f5": .f5,
            "f6": .f6, "f7": .f7, "f8": .f8, "f9": .f9, "f10": .f10,
            "f11": .f11, "f12": .f12, "f13": .f13, "f14": .f14, "f15": .f15,
            "f16": .f16, "f17": .f17, "f18": .f18, "f19": .f19, "f20": .f20,
        ]
        if let key = named[name] { return key }
        let characters: [Character: KeyboardShortcuts.Key] = [
            "a": .a, "b": .b, "c": .c, "d": .d, "e": .e, "f": .f,
            "g": .g, "h": .h, "i": .i, "j": .j, "k": .k, "l": .l,
            "m": .m, "n": .n, "o": .o, "p": .p, "q": .q, "r": .r,
            "s": .s, "t": .t, "u": .u, "v": .v, "w": .w, "x": .x,
            "y": .y, "z": .z, "0": .zero, "1": .one, "2": .two,
            "3": .three, "4": .four, "5": .five, "6": .six, "7": .seven,
            "8": .eight, "9": .nine,
        ]
        return name.count == 1 ? characters[name.first!] : nil
    }

    private func shortcutKeyName(_ key: KeyboardShortcuts.Key) -> String? {
        let names = [
            "space", "return", "tab", "escape", "left", "right", "up", "down", "delete",
            "backslash", "backtick", "comma", "equal", "minus", "period", "quote",
            "semicolon", "slash", "left-bracket", "right-bracket", "page-up", "page-down",
            "home", "end", "delete-forward", "help", "mute", "volume-up", "volume-down",
            "keypad-0", "keypad-1", "keypad-2", "keypad-3", "keypad-4", "keypad-5",
            "keypad-6", "keypad-7", "keypad-8", "keypad-9", "keypad-clear",
            "keypad-decimal", "keypad-divide", "keypad-enter", "keypad-equals",
            "keypad-minus", "keypad-multiply", "keypad-plus",
            "f1", "f2", "f3", "f4", "f5", "f6", "f7", "f8", "f9", "f10",
            "f11", "f12", "f13", "f14", "f15", "f16", "f17", "f18", "f19", "f20",
        ]
        for name in names where shortcutKey(name) == key { return name }
        for character in "abcdefghijklmnopqrstuvwxyz0123456789" {
            let name = String(character)
            if shortcutKey(name) == key { return name }
        }
        return nil
    }

    private func defaultShortcut(_ rawName: String) -> KeyboardShortcuts.Shortcut? {
        switch rawName.lowercased() {
        case "toggle-app": return .init(.space, modifiers: [.control, .option])
        case "capture-text": return .init(.c, modifiers: [.control, .option])
        case "capture-window": return .init(.w, modifiers: [.control, .option])
        case "capture-area": return .init(.s, modifiers: [.control, .option])
        case "capture-screen": return .init(.f, modifiers: [.control, .option])
        case "move-left": return .init(.leftArrow, modifiers: [.control, .command])
        case "move-right": return .init(.rightArrow, modifiers: [.control, .command])
        case "move-top": return .init(.upArrow, modifiers: [.control, .command])
        case "move-bottom": return .init(.downArrow, modifiers: [.control, .command])
        default: return nil
        }
    }

    private func requiredIdentifier(_ request: TomoRequest) throws -> String {
        try requiredValue(request.identifier, label: "Identifier")
    }

    private func nonEmptyModelName(_ raw: String) throws -> String {
        let model = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !model.isEmpty else {
            throw CompanionError.invalidArgument("Model name cannot be empty.")
        }
        return model
    }

    private func requiredValue(_ request: TomoRequest, label: String) throws -> String {
        try requiredValue(request.value, label: label)
    }

    private func requiredValue(_ value: String?, label: String) throws -> String {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmed.isEmpty else {
            throw CompanionError.invalidArgument("\(label) is required.")
        }
        return trimmed
    }

    private func requiredConfiguration(_ request: TomoRequest) throws -> TomoConfigurationInput {
        guard let input = request.configuration else {
            throw CompanionError.invalidArgument("A configuration key is required.")
        }
        return input
    }

    private func requireForce(_ request: TomoRequest, action: String) throws {
        guard request.force else {
            throw CompanionError.invalidArgument("Pass --force to \(action).")
        }
    }

    // MARK: History

    private var currentConversationID: String {
        AppState.shared.chatAppState.chatViewModel.conversationID.uuidString.lowercased()
    }

    /// Saves the visible conversation first, so reads include the latest settled reply.
    private func prepareHistoryRead() {
        let viewModel = AppState.shared.chatAppState.chatViewModel
        if !viewModel.isProcessing {
            viewModel.saveHistoryNow()
        }
    }

    /// Sends one response per selected conversation, then a final summary.
    private func historyExport(_ request: TomoRequest) throws -> AsyncThrowingStream<TomoResponse, Error> {
        guard let query = request.history,
              !query.identifiers.isEmpty || query.text != nil || query.all || query.hasFilters
        else {
            throw CompanionError.invalidArgument(
                "Choose what to export: conversation IDs, --query, filters such as --since, or --all."
            )
        }
        prepareHistoryRead()
        let identifiers = try historyStore.exportIdentifiers(query)
        guard !identifiers.isEmpty else {
            throw CompanionError.notFound("No saved conversations match.")
        }
        let store = historyStore
        let currentID = currentConversationID
        let requestID = request.id
        return AsyncThrowingStream { continuation in
            let task = Task.detached {
                do {
                    for identifier in identifiers {
                        try Task.checkCancellation()
                        var conversation = try store.conversation(id: identifier)
                        conversation.summary.isCurrent = identifier == currentID
                        continuation.yield(TomoResponse(
                            id: requestID,
                            success: true,
                            conversation: conversation,
                            isFinal: false
                        ))
                    }
                    let count = identifiers.count
                    continuation.yield(TomoResponse(
                        id: requestID,
                        success: true,
                        message: count == 1 ? "Exported 1 conversation." : "Exported \(count) conversations."
                    ))
                } catch {
                    continuation.yield(.failure(id: requestID, error: error))
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private func single(_ response: TomoResponse) -> AsyncThrowingStream<TomoResponse, Error> {
        AsyncThrowingStream { continuation in
            continuation.yield(response)
            continuation.finish()
        }
    }
}
