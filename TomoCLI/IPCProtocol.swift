import Foundation
import Security

public enum TomoCommand: String, Codable, Sendable {
  case status
  case version
  case show
  case hide
  case toggle
  case quit
  case prompt
  case submitToUI
  case providersList
  case providerAdd
  case providerUpdate
  case providerRemove
  case providerSelect
  case modelsList
  case modelAdd
  case modelRemove
  case modelSelect
  case personasList
  case personaShow
  case personaCreate
  case personaUpdate
  case personaRemove
  case personaSelect
  case personaClear
  case chatStatus
  case chatLast
  case chatSearch
  case chatClear
  case chatStop
  case chatRegenerate
  case chatDelete
  case chatDeleteLast
  case chatExport
  case configList
  case configGet
  case configSet
  case configReset
  case serverStatus
  case serverStart
  case serverStop
  case capture
  case windowMove
  case settingsOpen
  case aboutOpen
  case updatesCheck
  case hotkeysList
  case hotkeySet
  case hotkeyClear
  case hotkeyReset
  case historyList
  case historyShow
  case historySearch
  case historyExport
  case historyDelete
}

public enum TomoPromptMode: String, Codable, Sendable {
  case headless
  case ui
}

public struct TomoAttachmentInput: Codable, Equatable, Sendable {
  public var name: String
  public var mediaType: String
  public var data: Data

  public init(name: String, mediaType: String, data: Data) {
    self.name = name
    self.mediaType = mediaType
    self.data = data
  }
}

public struct TomoPromptInput: Codable, Equatable, Sendable {
  public var mode: TomoPromptMode
  public var text: String
  public var attachments: [TomoAttachmentInput]
  public var model: String?
  public var persona: String?
  public var noPersona: Bool
  public var systemPrompt: String?
  public var stream: Bool
  // Optional so requests from earlier CLI builds continue to decode.
  public var includeThinking: Bool?
  public var newChat: Bool
  public var options: [String: String]
  // Nil means save; only an explicit false (`--no-history`) skips conversation history.
  public var saveHistory: Bool?

  public init(
    mode: TomoPromptMode = .headless,
    text: String,
    attachments: [TomoAttachmentInput] = [],
    model: String? = nil,
    persona: String? = nil,
    noPersona: Bool = false,
    systemPrompt: String? = nil,
    stream: Bool = true,
    includeThinking: Bool = false,
    newChat: Bool = false,
    options: [String: String] = [:],
    saveHistory: Bool = true
  ) {
    self.mode = mode
    self.text = text
    self.attachments = attachments
    self.model = model
    self.persona = persona
    self.noPersona = noPersona
    self.systemPrompt = systemPrompt
    self.stream = stream
    self.includeThinking = includeThinking ? true : nil
    self.newChat = newChat
    self.options = options
    self.saveHistory = saveHistory ? nil : false
  }
}

public enum TomoHistorySource: String, Codable, Sendable, CaseIterable {
  case ui
  case headless
}

/// Selects saved conversations or messages. Relative dates are resolved by the CLI.
public struct TomoHistoryQuery: Codable, Equatable, Sendable {
  public var text: String?
  public var identifiers: [String]
  public var all: Bool
  public var since: Date?
  public var until: Date?
  public var source: TomoHistorySource?
  public var model: String?
  public var role: String?
  public var includeThinking: Bool
  public var raw: Bool
  public var groupByConversation: Bool
  public var limit: Int?

  public init(
    text: String? = nil,
    identifiers: [String] = [],
    all: Bool = false,
    since: Date? = nil,
    until: Date? = nil,
    source: TomoHistorySource? = nil,
    model: String? = nil,
    role: String? = nil,
    includeThinking: Bool = false,
    raw: Bool = false,
    groupByConversation: Bool = false,
    limit: Int? = nil
  ) {
    self.text = text
    self.identifiers = identifiers
    self.all = all
    self.since = since
    self.until = until
    self.source = source
    self.model = model
    self.role = role
    self.includeThinking = includeThinking
    self.raw = raw
    self.groupByConversation = groupByConversation
    self.limit = limit
  }

  public var hasFilters: Bool {
    since != nil || until != nil || source != nil || model != nil
  }
}

public struct TomoProviderInput: Codable, Equatable, Sendable {
  public var identifier: String?
  public var name: String?
  public var baseURL: String?
  public var isCustom: Bool?
  public var models: [String]?
  public var selectedModel: String?
  public var apiKey: String?
  public var select: Bool

  public init(
    identifier: String? = nil,
    name: String? = nil,
    baseURL: String? = nil,
    isCustom: Bool? = nil,
    models: [String]? = nil,
    selectedModel: String? = nil,
    apiKey: String? = nil,
    select: Bool = false
  ) {
    self.identifier = identifier
    self.name = name
    self.baseURL = baseURL
    self.isCustom = isCustom
    self.models = models
    self.selectedModel = selectedModel
    self.apiKey = apiKey
    self.select = select
  }
}

public struct TomoModelInput: Codable, Equatable, Sendable {
  public var provider: String?
  public var model: String

  public init(provider: String? = nil, model: String) {
    self.provider = provider
    self.model = model
  }
}

public struct TomoPersonaInput: Codable, Equatable, Sendable {
  public var identifier: String?
  public var name: String?
  public var prompt: String?

  public init(identifier: String? = nil, name: String? = nil, prompt: String? = nil) {
    self.identifier = identifier
    self.name = name
    self.prompt = prompt
  }
}

public struct TomoConfigurationInput: Codable, Equatable, Sendable {
  public var key: String
  public var value: String?

  public init(key: String, value: String? = nil) {
    self.key = key
    self.value = value
  }
}

public struct TomoHotkeyInput: Codable, Equatable, Sendable {
  public var name: String
  public var shortcut: String?

  public init(name: String, shortcut: String? = nil) {
    self.name = name
    self.shortcut = shortcut
  }
}

public struct TomoRequest: Codable, Sendable {
  public var id: UUID
  public var command: TomoCommand
  public var prompt: TomoPromptInput?
  public var provider: TomoProviderInput?
  public var model: TomoModelInput?
  public var persona: TomoPersonaInput?
  public var configuration: TomoConfigurationInput?
  public var hotkey: TomoHotkeyInput?
  public var identifier: String?
  public var query: [String]
  public var value: String?
  public var path: String?
  public var port: Int?
  public var force: Bool
  public var history: TomoHistoryQuery?

  public init(
    id: UUID = UUID(),
    command: TomoCommand,
    prompt: TomoPromptInput? = nil,
    provider: TomoProviderInput? = nil,
    model: TomoModelInput? = nil,
    persona: TomoPersonaInput? = nil,
    configuration: TomoConfigurationInput? = nil,
    hotkey: TomoHotkeyInput? = nil,
    identifier: String? = nil,
    query: [String] = [],
    value: String? = nil,
    path: String? = nil,
    port: Int? = nil,
    force: Bool = false,
    history: TomoHistoryQuery? = nil
  ) {
    self.id = id
    self.command = command
    self.prompt = prompt
    self.provider = provider
    self.model = model
    self.persona = persona
    self.configuration = configuration
    self.hotkey = hotkey
    self.identifier = identifier
    self.query = query
    self.value = value
    self.path = path
    self.port = port
    self.force = force
    self.history = history
  }
}

public struct TomoStatus: Codable, Equatable, Sendable {
  public var appName: String
  public var version: String
  public var build: String
  public var processIdentifier: Int32
  public var isFrontmost: Bool
  public var isVisible: Bool
  public var selectedModel: String?
  public var selectedPersona: String?
  public var isProcessing: Bool

  public init(
    appName: String,
    version: String,
    build: String,
    processIdentifier: Int32,
    isFrontmost: Bool,
    isVisible: Bool,
    selectedModel: String? = nil,
    selectedPersona: String? = nil,
    isProcessing: Bool = false
  ) {
    self.appName = appName
    self.version = version
    self.build = build
    self.processIdentifier = processIdentifier
    self.isFrontmost = isFrontmost
    self.isVisible = isVisible
    self.selectedModel = selectedModel
    self.selectedPersona = selectedPersona
    self.isProcessing = isProcessing
  }
}

public struct TomoProviderInfo: Codable, Equatable, Sendable {
  public var id: String
  public var identifier: String
  public var name: String
  public var baseURL: String
  public var isCustom: Bool
  public var models: [String]
  public var selectedModel: String?
  public var isSelected: Bool
  public var hasAPIKey: Bool
}

public struct TomoModelInfo: Codable, Equatable, Sendable {
  public var id: String
  public var name: String
  public var providerID: String
  public var providerName: String
  public var isSelected: Bool
}

public struct TomoPersonaInfo: Codable, Equatable, Sendable {
  public var id: String
  public var name: String
  public var prompt: String
  public var createdAt: Date
  public var updatedAt: Date
  public var isSelected: Bool
}

public struct TomoSettingInfo: Codable, Equatable, Sendable {
  public var key: String
  public var value: String
  public var valueType: String
  public var allowedValues: [String]?
}

public struct TomoServerInfo: Codable, Equatable, Sendable {
  public var enabled: Bool
  public var port: Int
  public var state: String
  public var error: String?
  public var baseURL: String
}

public struct TomoMessageInfo: Codable, Equatable, Sendable {
  public var id: String
  public var role: String
  public var content: String
  public var timestamp: Date
  public var imageCount: Int
  public var textAttachmentCount: Int
  public var model: String?
  public var personaID: String?
  public var wasTruncated: Bool
  public var error: String?
}

public struct TomoChatInfo: Codable, Equatable, Sendable {
  public var messages: [TomoMessageInfo]
  public var isProcessing: Bool
  public var draft: String
  public var pendingImageCount: Int
  public var pendingTextAttachmentCount: Int
}

public struct TomoHotkeyInfo: Codable, Equatable, Sendable {
  public var name: String
  public var shortcut: String?
}

public struct TomoInferenceResult: Codable, Equatable, Sendable {
  public var text: String
  public var model: String
  public var provider: String
  public var persona: String?
  public var durationMilliseconds: Int
  public var inputTokens: Int?
  public var outputTokens: Int?
  public var thinking: String? = nil
}

public struct TomoCapturedText: Codable, Equatable, Sendable {
  public var sourceApp: String
  public var text: String

  public init(sourceApp: String, text: String) {
    self.sourceApp = sourceApp
    self.text = text
  }
}

public struct TomoHistoryMessage: Codable, Equatable, Sendable {
  public var id: String
  public var role: String
  public var content: String
  public var thinking: String?
  public var timestamp: Date
  public var model: String?
  public var personaID: String?
  public var personaName: String?
  public var wasTruncated: Bool
  public var error: String?
  public var imageCount: Int
  public var capturedTexts: [TomoCapturedText]

  public init(
    id: String,
    role: String,
    content: String,
    thinking: String? = nil,
    timestamp: Date,
    model: String? = nil,
    personaID: String? = nil,
    personaName: String? = nil,
    wasTruncated: Bool = false,
    error: String? = nil,
    imageCount: Int = 0,
    capturedTexts: [TomoCapturedText] = []
  ) {
    self.id = id
    self.role = role
    self.content = content
    self.thinking = thinking
    self.timestamp = timestamp
    self.model = model
    self.personaID = personaID
    self.personaName = personaName
    self.wasTruncated = wasTruncated
    self.error = error
    self.imageCount = imageCount
    self.capturedTexts = capturedTexts
  }
}

public struct TomoConversationSummary: Codable, Equatable, Sendable {
  public var id: String
  public var source: TomoHistorySource
  public var title: String
  public var createdAt: Date
  public var updatedAt: Date
  public var messageCount: Int
  public var models: [String]
  public var isCurrent: Bool

  public init(
    id: String,
    source: TomoHistorySource,
    title: String,
    createdAt: Date,
    updatedAt: Date,
    messageCount: Int,
    models: [String] = [],
    isCurrent: Bool = false
  ) {
    self.id = id
    self.source = source
    self.title = title
    self.createdAt = createdAt
    self.updatedAt = updatedAt
    self.messageCount = messageCount
    self.models = models
    self.isCurrent = isCurrent
  }
}

public struct TomoConversationInfo: Codable, Equatable, Sendable {
  public var summary: TomoConversationSummary
  public var messages: [TomoHistoryMessage]

  public init(summary: TomoConversationSummary, messages: [TomoHistoryMessage]) {
    self.summary = summary
    self.messages = messages
  }
}

public struct TomoHistoryMatch: Codable, Equatable, Sendable {
  public var conversationID: String
  public var conversationTitle: String
  public var source: TomoHistorySource
  public var messageID: String
  public var role: String
  public var timestamp: Date
  public var model: String?
  /// Matched terms are wrapped in `TomoHistoryMatch.highlightStart` and `highlightEnd`.
  public var excerpt: String
  public var matchCount: Int

  public static let highlightStart = "\u{2}"
  public static let highlightEnd = "\u{3}"

  public init(
    conversationID: String,
    conversationTitle: String,
    source: TomoHistorySource,
    messageID: String,
    role: String,
    timestamp: Date,
    model: String? = nil,
    excerpt: String,
    matchCount: Int = 1
  ) {
    self.conversationID = conversationID
    self.conversationTitle = conversationTitle
    self.source = source
    self.messageID = messageID
    self.role = role
    self.timestamp = timestamp
    self.model = model
    self.excerpt = excerpt
    self.matchCount = matchCount
  }

  public var plainExcerpt: String {
    excerpt
      .replacingOccurrences(of: Self.highlightStart, with: "")
      .replacingOccurrences(of: Self.highlightEnd, with: "")
  }
}

public struct TomoChatExportInfo: Codable, Equatable, Sendable {
  public var stagingPath: String

  public init(stagingPath: String) {
    self.stagingPath = stagingPath
  }
}

public struct TomoResponse: Codable, Sendable {
  public var id: UUID
  public var success: Bool
  public var errorCode: String?
  public var message: String?
  public var status: TomoStatus?
  public var providers: [TomoProviderInfo]?
  public var models: [TomoModelInfo]?
  public var personas: [TomoPersonaInfo]?
  public var settings: [TomoSettingInfo]?
  public var server: TomoServerInfo?
  public var chat: TomoChatInfo?
  public var hotkeys: [TomoHotkeyInfo]?
  public var inference: TomoInferenceResult?
  public var chatExport: TomoChatExportInfo?
  public var outputChunk: String?
  public var thinkingChunk: String?
  public var conversations: [TomoConversationSummary]?
  public var conversation: TomoConversationInfo?
  public var historyMatches: [TomoHistoryMatch]?
  public var isFinal: Bool

  public init(
    id: UUID,
    success: Bool,
    errorCode: String? = nil,
    message: String? = nil,
    status: TomoStatus? = nil,
    providers: [TomoProviderInfo]? = nil,
    models: [TomoModelInfo]? = nil,
    personas: [TomoPersonaInfo]? = nil,
    settings: [TomoSettingInfo]? = nil,
    server: TomoServerInfo? = nil,
    chat: TomoChatInfo? = nil,
    hotkeys: [TomoHotkeyInfo]? = nil,
    inference: TomoInferenceResult? = nil,
    chatExport: TomoChatExportInfo? = nil,
    outputChunk: String? = nil,
    thinkingChunk: String? = nil,
    conversations: [TomoConversationSummary]? = nil,
    conversation: TomoConversationInfo? = nil,
    historyMatches: [TomoHistoryMatch]? = nil,
    isFinal: Bool = true
  ) {
    self.id = id
    self.success = success
    self.errorCode = errorCode
    self.message = message
    self.status = status
    self.providers = providers
    self.models = models
    self.personas = personas
    self.settings = settings
    self.server = server
    self.chat = chat
    self.hotkeys = hotkeys
    self.inference = inference
    self.chatExport = chatExport
    self.outputChunk = outputChunk
    self.thinkingChunk = thinkingChunk
    self.conversations = conversations
    self.conversation = conversation
    self.historyMatches = historyMatches
    self.isFinal = isFinal
  }

  public static func failure(id: UUID, error: Error) -> TomoResponse {
    if let companionError = error as? CompanionError {
      return TomoResponse(
        id: id,
        success: false,
        errorCode: companionError.code,
        message: companionError.localizedDescription
      )
    }

    return TomoResponse(
      id: id,
      success: false,
      errorCode: "internal_error",
      message: error.localizedDescription
    )
  }
}

public enum TomoCompanionPaths {
  public static var applicationGroupIdentifier: String? {
    guard let task = SecTaskCreateFromSelf(nil),
          let groups = SecTaskCopyValueForEntitlement(
            task,
            "com.apple.security.application-groups" as CFString,
            nil
          ) as? [String]
    else {
      return nil
    }
    return groups.first
  }

  public static var sharedContainerDirectory: URL {
    if let group = applicationGroupIdentifier,
       let container = FileManager.default.containerURL(
         forSecurityApplicationGroupIdentifier: group
       )
    {
      return container
    }

    // Unsigned unit-test hosts don't have an App Group entitlement.
    return FileManager.default.homeDirectoryForCurrentUser
      .appendingPathComponent("Library/Application Support", isDirectory: true)
      .appendingPathComponent("Tomo", isDirectory: true)
  }

  public static var applicationSupportDirectory: URL {
    sharedContainerDirectory
  }

  public static var socketURL: URL {
    sharedContainerDirectory
      .appendingPathComponent("IPC", isDirectory: true)
      .appendingPathComponent("tomo.sock")
  }

  public static var historyDatabaseURL: URL {
    sharedContainerDirectory.appendingPathComponent("history.sqlite")
  }

  public static var chatExportStagingDirectory: URL {
    sharedContainerDirectory.appendingPathComponent("ChatExports", isDirectory: true)
  }
}

extension JSONEncoder {
  public static var tomoCompanion: JSONEncoder {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    encoder.dateEncodingStrategy = .iso8601
    return encoder
  }
}

extension JSONDecoder {
  public static var tomoCompanion: JSONDecoder {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    return decoder
  }
}
