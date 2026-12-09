import Foundation

struct CLIUsageError: LocalizedError {
  let message: String

  init(_ message: String) {
    self.message = message
  }

  var errorDescription: String? { message }
}

enum CLIInvocationKind {
  case help(String)
  case request(TomoRequest)
}

struct CLIInvocation {
  let kind: CLIInvocationKind
  let json: Bool
  let streamsPlainText: Bool
  var historyExport: HistoryExportOptions? = nil

  var showsThinking: Bool {
    guard !json, case let .request(request) = kind else { return false }
    return request.command == .prompt && request.prompt?.mode == .headless
      && request.prompt?.includeThinking == true
  }
}

enum CLIHelp {
  static let root = """
    Tomo CLI

    Usage:
      tomo [PROMPT] [options]                 Run headless inference
      tomo prompt [PROMPT] [options]          Run headless inference
      tomo ui [PROMPT] [options]              Show Tomo and submit to the UI

    Prompt options:
      -m, --model MODEL                       Configured model ID or unique model name
      -p, --persona PERSONA                   Persona name or UUID
      --no-persona                            Ignore the selected persona
      -s, --system TEXT                       Additional system prompt
      -a, --attachment PATH|URL|-             Attach an image; repeatable
      --at PATH|URL|- MIME                    Attach an image with an explicit MIME type
      -o, --option NAME VALUE                 Provider option; repeatable
      --no-stream                             Wait for the complete response
      --thinking                              Include thinking summaries; text goes to stderr
      --new                                   Start a new chat before UI submission
      --no-history                            Don't save this headless run to history
      --json                                  Emit machine-readable JSON

    Commands:
      status | version | show | hide | toggle | quit
      providers [list|add|update|remove|select]
      models [list|add|remove|select]
      personas [list|show|create|update|remove|select|clear]
      chat [status|last|search|clear|stop|regenerate|delete|delete-last|export]
      history [list|show|search|export|delete]
      config [list|get|set|reset]
      server [status|start|stop|models]
      capture <text|window|area|screen>
      window <show|hide|toggle|move>
      settings [Providers|API|UI|Personas|Hotkeys|Accessibility|Updates]
      about
      updates check
      hotkeys [list|set|clear|reset]

    Text from stdin is prepended to PROMPT. Use '-a -' or '--at - MIME' to read an
    image from stdin instead. Headless invocations are independent; use 'tomo ui'
    for the persistent in-app conversation. Both are saved to history; see
    'tomo help history'. Destructive commands require --force.
    """

  static func command(_ name: String) -> String {
    switch name {
    case "providers":
      return """
        Usage:
          tomo providers [list]
          tomo providers add --name NAME --base-url URL [--api-key KEY]
            [--model MODEL ...] [--selected-model MODEL] [--custom|--built-in] [--select]
          tomo providers update ID [--name NAME] [--base-url URL] [--api-key KEY]
            [--model MODEL ...] [--selected-model MODEL] [--custom|--built-in] [--select]
          tomo providers remove ID --force
          tomo providers select ID

        Use --api-key-stdin to read a key without placing it in shell history.
        """
    case "models":
      return """
        Usage:
          tomo models [list] [-q QUERY ...]
          tomo models select MODEL
          tomo models add MODEL --provider PROVIDER
          tomo models remove MODEL [--provider PROVIDER] --force
        """
    case "personas":
      return """
        Usage:
          tomo personas [list]
          tomo personas show PERSONA
          tomo personas create NAME (--prompt TEXT | --prompt-file PATH)
          tomo personas update PERSONA [--name NAME] [--prompt TEXT | --prompt-file PATH]
          tomo personas remove PERSONA --force
          tomo personas select PERSONA
          tomo personas clear
        """
    case "chat":
      return """
        Usage:
          tomo chat status
          tomo chat last [--role user|assistant|system]
          tomo chat search QUERY
          tomo chat clear --force
          tomo chat stop
          tomo chat regenerate [MESSAGE_ID]
          tomo chat delete MESSAGE_ID --force
          tomo chat delete-last --force
          tomo chat export PATH [--force]
        """
    case "history":
      return """
        Usage:
          tomo history search QUERY [filters] [--role ROLE] [--thinking]
                              [--conversations] [--limit N] [--raw]
          tomo history export [ID...] [--query QUERY] [filters] [--all]
                              [-f md|txt|json|jsonl|openai] [-o FILE | --split DIR] [--force]
          tomo history [list] [filters] [--limit N]
          tomo history show [ID|last] [--thinking]
          tomo history delete ID... --force

        Filters: --since DATE  --until DATE  --source ui|headless  --model MODEL
        DATE is YYYY-MM-DD, an ISO 8601 time, or a span such as 30m, 2h, 3d, 2w.
        IDs may be shortened to a unique prefix of at least 6 characters.

        Search matches every word, in any order. Use "quoted phrases" for exact
        phrases and a trailing * for prefixes (export*); --raw accepts full SQLite
        FTS5 syntax. --conversations lists each conversation once.

        Export writes to stdout unless -o or --split is given. Choose IDs,
        --query (exports each matching conversation in full), filters alone,
        or --all. Formats:
          md      Markdown transcript (default)
          txt     Plain text
          json    Full saved record (an array unless one ID is given)
          jsonl   One message per line
          openai  One {"messages": [...]} line per conversation

        Turn saving off with 'tomo config set history-enabled false', or skip one
        headless run with 'tomo PROMPT --no-history'. Images are saved as counts.
        """
    case "config":
      return """
        Usage:
          tomo config list
          tomo config get KEY
          tomo config set KEY VALUE
          tomo config reset KEY
        """
    case "server":
      return """
        Usage:
          tomo server status
          tomo server start [--port PORT]
          tomo server stop
          tomo server models
        """
    case "hotkeys":
      return """
        Usage:
          tomo hotkeys list
          tomo hotkeys set NAME SHORTCUT
          tomo hotkeys clear NAME
          tomo hotkeys reset NAME

        Example: tomo hotkeys set toggle-app control+option+space
        """
    default:
      return root
    }
  }
}

enum CLIArgumentParser {
  static func parse(arguments: [String], stdinData: Data?) throws -> CLIInvocation {
    let optionBoundary = arguments.firstIndex(of: "--") ?? arguments.endIndex
    let json = arguments[..<optionBoundary].contains("--json")
    let filtered = arguments.enumerated().compactMap { index, argument in
      index < optionBoundary && argument == "--json" ? nil : argument
    }

    if filtered.isEmpty {
      if let stdinData, !stdinData.isEmpty {
        return try prompt(arguments: [], stdinData: stdinData, mode: .headless, json: json)
      }
      return CLIInvocation(kind: .help(CLIHelp.root), json: json, streamsPlainText: false)
    }

    let first = filtered[0]
    if first == "help" || first == "--help" || first == "-h" {
      return CLIInvocation(
        kind: .help(CLIHelp.command(filtered.dropFirst().first ?? "")),
        json: json,
        streamsPlainText: false
      )
    }
    let helpBoundary = filtered.firstIndex(of: "--") ?? filtered.endIndex
    let commandOptions = filtered.prefix(upTo: helpBoundary).dropFirst()
    if commandOptions.contains("--help") || commandOptions.contains("-h")
    {
      return CLIInvocation(
        kind: .help(CLIHelp.command(first)),
        json: json,
        streamsPlainText: false
      )
    }

    switch first {
    case "prompt":
      return try prompt(
        arguments: Array(filtered.dropFirst()),
        stdinData: stdinData,
        mode: .headless,
        json: json
      )
    case "ui":
      return try prompt(
        arguments: Array(filtered.dropFirst()),
        stdinData: stdinData,
        mode: .ui,
        json: json
      )
    case "status", "version", "--version", "show", "hide", "toggle", "quit", "about":
      guard filtered.count == 1 else { throw CLIUsageError("Too many arguments for '\(first)'.") }
      let command: TomoCommand
      switch first {
      case "status": command = .status
      case "version", "--version": command = .version
      case "show": command = .show
      case "hide": command = .hide
      case "toggle": command = .toggle
      case "quit": command = .quit
      default: command = .aboutOpen
      }
      return request(TomoRequest(command: command), json: json)
    case "providers":
      return try providers(Array(filtered.dropFirst()), stdinData: stdinData, json: json)
    case "models":
      return try models(Array(filtered.dropFirst()), json: json)
    case "personas":
      return try personas(Array(filtered.dropFirst()), stdinData: stdinData, json: json)
    case "chat":
      return try chat(Array(filtered.dropFirst()), json: json)
    case "history":
      return try CLIHistoryParser.parse(Array(filtered.dropFirst()), json: json)
    case "config":
      return try config(Array(filtered.dropFirst()), json: json)
    case "server":
      return try server(Array(filtered.dropFirst()), json: json)
    case "capture":
      guard filtered.count == 2 else {
        throw CLIUsageError("Usage: tomo capture <text|window|area|screen>")
      }
      return request(TomoRequest(command: .capture, value: filtered[1]), json: json)
    case "window":
      return try window(Array(filtered.dropFirst()), json: json)
    case "settings":
      guard filtered.count <= 2 else { throw CLIUsageError("Usage: tomo settings [TAB]") }
      let validTabs = [
        "Providers", "API", "UI", "Personas", "Hotkeys", "Accessibility", "Updates",
      ]
      let requestedTab = filtered.dropFirst().first
      let tab = try requestedTab.map { requested in
        guard let match = validTabs.first(where: {
          $0.caseInsensitiveCompare(requested) == .orderedSame
        }) else {
          throw CLIUsageError(
            "Unknown settings tab '\(requested)'. Choose \(validTabs.joined(separator: ", "))."
          )
        }
        return match
      }
      return request(
        TomoRequest(command: .settingsOpen, value: tab),
        json: json
      )
    case "updates":
      guard filtered.count == 2, filtered[1] == "check" else {
        throw CLIUsageError("Usage: tomo updates check")
      }
      return request(TomoRequest(command: .updatesCheck), json: json)
    case "hotkeys":
      return try hotkeys(Array(filtered.dropFirst()), json: json)
    default:
      return try prompt(arguments: filtered, stdinData: stdinData, mode: .headless, json: json)
    }
  }

  private static func prompt(
    arguments: [String],
    stdinData: Data?,
    mode: TomoPromptMode,
    json: Bool
  ) throws -> CLIInvocation {
    var cursor = ArgumentCursor(arguments)
    var words: [String] = []
    var model: String?
    var persona: String?
    var noPersona = false
    var systemPrompt: String?
    var stream = true
    var includeThinking = false
    var newChat = false
    var saveHistory = true
    var attachmentSpecs: [(source: String, mediaType: String?)] = []
    var options: [String: String] = [:]
    var parsingOptions = true

    while let argument = cursor.next() {
      if parsingOptions, argument == "--" {
        parsingOptions = false
      } else if parsingOptions, ["-m", "--model"].contains(argument) {
        model = try cursor.requiredValue(after: argument)
      } else if parsingOptions, ["-p", "--persona"].contains(argument) {
        persona = try cursor.requiredValue(after: argument)
      } else if parsingOptions, argument == "--no-persona" {
        noPersona = true
      } else if parsingOptions, ["-s", "--system"].contains(argument) {
        systemPrompt = try cursor.requiredValue(after: argument)
      } else if parsingOptions, ["-a", "--attachment"].contains(argument) {
        attachmentSpecs.append((try cursor.requiredValue(after: argument), nil))
      } else if parsingOptions, ["--at", "--attachment-type"].contains(argument) {
        let source = try cursor.requiredValue(after: argument)
        let mediaType = try cursor.requiredValue(after: argument)
        attachmentSpecs.append((source, mediaType))
      } else if parsingOptions, ["-o", "--option"].contains(argument) {
        let name = try cursor.requiredValue(after: argument)
        options[name] = try cursor.requiredValue(after: argument)
      } else if parsingOptions, argument == "--no-stream" {
        stream = false
      } else if parsingOptions, argument == "--stream" {
        stream = true
      } else if parsingOptions, argument == "--thinking" {
        includeThinking = true
      } else if parsingOptions, argument == "--new" {
        newChat = true
      } else if parsingOptions, argument == "--no-history" {
        saveHistory = false
      } else if parsingOptions, argument == "--ui" {
        return try prompt(
          arguments: arguments.filter { $0 != "--ui" },
          stdinData: stdinData,
          mode: .ui,
          json: json
        )
      } else if parsingOptions, argument.hasPrefix("-") {
        throw CLIUsageError("Unknown prompt option '\(argument)'.")
      } else {
        words.append(argument)
      }
    }

    if persona != nil, noPersona {
      throw CLIUsageError("Use either --persona or --no-persona, not both.")
    }
    if mode == .headless, newChat {
      throw CLIUsageError("--new is only available with 'tomo ui'.")
    }
    if mode == .ui, !saveHistory {
      throw CLIUsageError(
        "--no-history applies to headless runs; the in-app conversation follows 'history-enabled'."
      )
    }
    if mode == .ui, !options.isEmpty {
      throw CLIUsageError("Provider --option values are only available in headless mode.")
    }
    let stdinAttachmentCount = attachmentSpecs.count { $0.source == "-" }
    guard stdinAttachmentCount <= 1 else {
      throw CLIUsageError("Standard input can only be used for one image attachment.")
    }
    let readsAttachmentFromStdin = stdinAttachmentCount == 1
    var textParts: [String] = []
    if let stdinData, !stdinData.isEmpty, !readsAttachmentFromStdin {
      guard let stdinText = String(data: stdinData, encoding: .utf8) else {
        throw CLIUsageError("Standard input is not UTF-8 text. Use '-a -' for image data.")
      }
      textParts.append(stdinText.trimmingCharacters(in: .newlines))
    }
    if !words.isEmpty { textParts.append(words.joined(separator: " ")) }

    let attachments = try attachmentSpecs.map {
      try CLIAttachmentLoader.load(
        source: $0.source,
        explicitMediaType: $0.mediaType,
        stdinData: stdinData
      )
    }
    let totalAttachmentBytes = attachments.reduce(0) { $0 + $1.data.count }
    guard totalAttachmentBytes <= 20 * 1_024 * 1_024 else {
      throw CLIUsageError("Attachments exceed the 20 MB total limit.")
    }
    let text = textParts.filter { !$0.isEmpty }.joined(separator: "\n\n")
    guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !attachments.isEmpty else {
      throw CLIUsageError("A prompt or at least one image is required.")
    }
    let input = TomoPromptInput(
      mode: mode,
      text: text,
      attachments: attachments,
      model: model,
      persona: persona,
      noPersona: noPersona,
      systemPrompt: systemPrompt,
      stream: stream,
      includeThinking: includeThinking,
      newChat: newChat,
      options: options,
      saveHistory: saveHistory
    )
    let command: TomoCommand = mode == .ui ? .submitToUI : .prompt
    return CLIInvocation(
      kind: .request(TomoRequest(command: command, prompt: input)),
      json: json,
      streamsPlainText: mode == .headless && stream && !json
    )
  }

  private static func providers(
    _ arguments: [String],
    stdinData: Data?,
    json: Bool
  ) throws -> CLIInvocation {
    let action = arguments.first ?? "list"
    if action == "list" {
      guard arguments.count <= 1 else { throw CLIUsageError(CLIHelp.command("providers")) }
      return request(TomoRequest(command: .providersList), json: json)
    }
    if action == "select" || action == "remove" {
      guard arguments.count >= 2 else { throw CLIUsageError(CLIHelp.command("providers")) }
      let force = arguments.dropFirst(2).contains("--force")
      let extras = arguments.dropFirst(2).filter { $0 != "--force" }
      guard extras.isEmpty else { throw CLIUsageError(CLIHelp.command("providers")) }
      return request(TomoRequest(
        command: action == "select" ? .providerSelect : .providerRemove,
        identifier: arguments[1],
        force: force
      ), json: json)
    }
    guard action == "add" || action == "update" else {
      throw CLIUsageError(CLIHelp.command("providers"))
    }

    var cursor = ArgumentCursor(Array(arguments.dropFirst()))
    var identifier: String?
    if action == "update", let first = cursor.peek(), !first.hasPrefix("-") {
      identifier = cursor.next()
    }
    var name: String?
    var baseURL: String?
    var apiKey: String?
    var models: [String] = []
    var hasModels = false
    var selectedModel: String?
    var isCustom: Bool?
    var select = false
    var readAPIKeyFromArgument = false
    var readAPIKeyFromStdin = false
    while let argument = cursor.next() {
      switch argument {
      case "--name": name = try cursor.requiredValue(after: argument)
      case "--base-url": baseURL = try cursor.requiredValue(after: argument)
      case "--api-key":
        readAPIKeyFromArgument = true
        apiKey = try cursor.requiredValue(after: argument)
      case "--api-key-stdin":
        readAPIKeyFromStdin = true
        guard let stdinData, let value = String(data: stdinData, encoding: .utf8) else {
          throw CLIUsageError("--api-key-stdin requires UTF-8 standard input.")
        }
        apiKey = value.trimmingCharacters(in: .whitespacesAndNewlines)
      case "--model":
        models.append(try cursor.requiredValue(after: argument))
        hasModels = true
      case "--selected-model": selectedModel = try cursor.requiredValue(after: argument)
      case "--custom": isCustom = true
      case "--built-in": isCustom = false
      case "--select": select = true
      default: throw CLIUsageError("Unknown provider option '\(argument)'.")
      }
    }
    guard !readAPIKeyFromArgument || !readAPIKeyFromStdin else {
      throw CLIUsageError("Use either --api-key or --api-key-stdin, not both.")
    }
    let input = TomoProviderInput(
      identifier: identifier,
      name: name,
      baseURL: baseURL,
      isCustom: isCustom,
      models: hasModels ? models : nil,
      selectedModel: selectedModel,
      apiKey: apiKey,
      select: select
    )
    return request(
      TomoRequest(command: action == "add" ? .providerAdd : .providerUpdate, provider: input),
      json: json
    )
  }

  private static func models(_ arguments: [String], json: Bool) throws -> CLIInvocation {
    let action = arguments.first ?? "list"
    if action == "list" || action.hasPrefix("-") {
      var cursor = ArgumentCursor(action == "list" ? Array(arguments.dropFirst()) : arguments)
      var query: [String] = []
      while let option = cursor.next() {
        guard option == "-q" || option == "--query" else {
          throw CLIUsageError(CLIHelp.command("models"))
        }
        query.append(try cursor.requiredValue(after: option))
      }
      return request(TomoRequest(command: .modelsList, query: query), json: json)
    }
    if action == "select" {
      guard arguments.count == 2 else { throw CLIUsageError(CLIHelp.command("models")) }
      return request(TomoRequest(command: .modelSelect, identifier: arguments[1]), json: json)
    }
    guard action == "add" || action == "remove", arguments.count >= 2 else {
      throw CLIUsageError(CLIHelp.command("models"))
    }
    let modelName = arguments[1].trimmingCharacters(in: .whitespacesAndNewlines)
    guard !modelName.isEmpty else { throw CLIUsageError("Model name cannot be empty.") }
    var cursor = ArgumentCursor(Array(arguments.dropFirst(2)))
    var provider: String?
    var force = false
    while let option = cursor.next() {
      switch option {
      case "--provider": provider = try cursor.requiredValue(after: option)
      case "--force": force = true
      default: throw CLIUsageError(CLIHelp.command("models"))
      }
    }
    return request(TomoRequest(
      command: action == "add" ? .modelAdd : .modelRemove,
      model: TomoModelInput(provider: provider, model: modelName),
      force: force
    ), json: json)
  }

  private static func personas(
    _ arguments: [String],
    stdinData: Data?,
    json: Bool
  ) throws -> CLIInvocation {
    let action = arguments.first ?? "list"
    if action == "list" {
      guard arguments.count <= 1 else { throw CLIUsageError(CLIHelp.command("personas")) }
      return request(TomoRequest(command: .personasList), json: json)
    }
    if action == "clear" {
      guard arguments.count == 1 else { throw CLIUsageError(CLIHelp.command("personas")) }
      return request(TomoRequest(command: .personaClear), json: json)
    }
    if ["show", "select", "remove"].contains(action) {
      guard arguments.count >= 2 else { throw CLIUsageError(CLIHelp.command("personas")) }
      let force = arguments.dropFirst(2).contains("--force")
      let extras = arguments.dropFirst(2).filter { $0 != "--force" }
      guard extras.isEmpty else { throw CLIUsageError(CLIHelp.command("personas")) }
      let command: TomoCommand = action == "show"
        ? .personaShow
        : (action == "select" ? .personaSelect : .personaRemove)
      return request(TomoRequest(
        command: command,
        identifier: arguments[1],
        force: force
      ), json: json)
    }
    guard action == "create" || action == "update", arguments.count >= 2 else {
      throw CLIUsageError(CLIHelp.command("personas"))
    }
    let identifierOrName = arguments[1]
    var cursor = ArgumentCursor(Array(arguments.dropFirst(2)))
    var name: String? = action == "create" ? identifierOrName : nil
    var prompt: String?
    var readPromptFromArgument = false
    var readPromptFromFile = false
    while let option = cursor.next() {
      switch option {
      case "--name": name = try cursor.requiredValue(after: option)
      case "--prompt":
        readPromptFromArgument = true
        prompt = try cursor.requiredValue(after: option)
      case "--prompt-file":
        readPromptFromFile = true
        let path = try cursor.requiredValue(after: option)
        prompt = try String(contentsOfFile: path, encoding: .utf8)
      default: throw CLIUsageError(CLIHelp.command("personas"))
      }
    }
    guard !readPromptFromArgument || !readPromptFromFile else {
      throw CLIUsageError("Use either --prompt or --prompt-file, not both.")
    }
    if prompt == nil, let stdinData, !stdinData.isEmpty {
      guard let value = String(data: stdinData, encoding: .utf8) else {
        throw CLIUsageError("Persona prompt input must be UTF-8 text.")
      }
      prompt = value.trimmingCharacters(in: .newlines)
    }
    return request(TomoRequest(
      command: action == "create" ? .personaCreate : .personaUpdate,
      persona: TomoPersonaInput(
        identifier: action == "update" ? identifierOrName : nil,
        name: name,
        prompt: prompt
      )
    ), json: json)
  }

  private static func chat(_ arguments: [String], json: Bool) throws -> CLIInvocation {
    let action = arguments.first ?? "status"
    let force = arguments.dropFirst().contains("--force")
    let positional = arguments.dropFirst().filter { $0 != "--force" }
    let command: TomoCommand
    var path: String?
    var identifier: String?
    var value: String?
    switch action {
    case "status": command = .chatStatus
    case "last":
      command = .chatLast
      if positional.isEmpty {
        break
      }
      guard positional.count == 2, positional[0] == "--role" else {
        throw CLIUsageError(CLIHelp.command("chat"))
      }
      value = positional[1]
    case "search":
      command = .chatSearch
      guard !positional.isEmpty else { throw CLIUsageError(CLIHelp.command("chat")) }
      value = positional.joined(separator: " ")
    case "clear", "new": command = .chatClear
    case "stop": command = .chatStop
    case "regenerate":
      command = .chatRegenerate
      guard positional.count <= 1 else { throw CLIUsageError(CLIHelp.command("chat")) }
      identifier = positional.first
    case "delete":
      command = .chatDelete
      guard positional.count == 1 else { throw CLIUsageError(CLIHelp.command("chat")) }
      identifier = positional[0]
    case "delete-last": command = .chatDeleteLast
    case "export":
      command = .chatExport
      guard positional.count == 1 else { throw CLIUsageError(CLIHelp.command("chat")) }
      let suppliedPath = positional[0]
      if suppliedPath.hasPrefix("/") {
        path = URL(fileURLWithPath: suppliedPath).standardizedFileURL.path
      } else {
        path = URL(
          fileURLWithPath: suppliedPath,
          relativeTo: URL(
            fileURLWithPath: FileManager.default.currentDirectoryPath,
            isDirectory: true
          )
        ).standardizedFileURL.path
      }
    default: throw CLIUsageError(CLIHelp.command("chat"))
    }
    if ["status", "clear", "new", "stop", "delete-last"].contains(action), !positional.isEmpty {
      throw CLIUsageError(CLIHelp.command("chat"))
    }
    return request(TomoRequest(
      command: command,
      identifier: identifier,
      value: value,
      path: path,
      force: force
    ), json: json)
  }

  private static func config(_ arguments: [String], json: Bool) throws -> CLIInvocation {
    let action = arguments.first ?? "list"
    switch action {
    case "list":
      guard arguments.count == 1 || arguments.isEmpty else {
        throw CLIUsageError(CLIHelp.command("config"))
      }
      return request(TomoRequest(command: .configList), json: json)
    case "get", "reset":
      guard arguments.count == 2 else { throw CLIUsageError(CLIHelp.command("config")) }
      return request(TomoRequest(
        command: action == "get" ? .configGet : .configReset,
        configuration: TomoConfigurationInput(key: arguments[1])
      ), json: json)
    case "set":
      guard arguments.count == 3 else { throw CLIUsageError(CLIHelp.command("config")) }
      return request(TomoRequest(
        command: .configSet,
        configuration: TomoConfigurationInput(key: arguments[1], value: arguments[2])
      ), json: json)
    default:
      throw CLIUsageError(CLIHelp.command("config"))
    }
  }

  private static func server(_ arguments: [String], json: Bool) throws -> CLIInvocation {
    let action = arguments.first ?? "status"
    switch action {
    case "status":
      guard arguments.count <= 1 else { throw CLIUsageError(CLIHelp.command("server")) }
      return request(TomoRequest(command: .serverStatus), json: json)
    case "stop":
      guard arguments.count == 1 else { throw CLIUsageError(CLIHelp.command("server")) }
      return request(TomoRequest(command: .serverStop), json: json)
    case "models":
      guard arguments.count == 1 else { throw CLIUsageError(CLIHelp.command("server")) }
      return request(TomoRequest(command: .modelsList), json: json)
    case "start":
      var cursor = ArgumentCursor(Array(arguments.dropFirst()))
      var port: Int?
      while let option = cursor.next() {
        guard option == "--port",
              let parsed = Int(try cursor.requiredValue(after: option)),
              (1024 ... 65_535).contains(parsed)
        else { throw CLIUsageError(CLIHelp.command("server")) }
        port = parsed
      }
      return request(TomoRequest(command: .serverStart, port: port), json: json)
    default:
      throw CLIUsageError(CLIHelp.command("server"))
    }
  }

  private static func window(_ arguments: [String], json: Bool) throws -> CLIInvocation {
    guard let action = arguments.first else {
      throw CLIUsageError("Usage: tomo window <show|hide|toggle|move>")
    }
    switch action {
    case "show", "hide", "toggle":
      guard arguments.count == 1 else { throw CLIUsageError("Too many window arguments.") }
      let command: TomoCommand = action == "show" ? .show : (action == "hide" ? .hide : .toggle)
      return request(TomoRequest(command: command), json: json)
    case "move":
      guard arguments.count == 2 else {
        throw CLIUsageError("Usage: tomo window move <left|right|top|bottom>")
      }
      return request(TomoRequest(command: .windowMove, value: arguments[1]), json: json)
    default:
      throw CLIUsageError("Usage: tomo window <show|hide|toggle|move>")
    }
  }

  private static func hotkeys(_ arguments: [String], json: Bool) throws -> CLIInvocation {
    let action = arguments.first ?? "list"
    switch action {
    case "list":
      guard arguments.count <= 1 else { throw CLIUsageError(CLIHelp.command("hotkeys")) }
      return request(TomoRequest(command: .hotkeysList), json: json)
    case "set":
      guard arguments.count == 3 else { throw CLIUsageError(CLIHelp.command("hotkeys")) }
      return request(TomoRequest(
        command: .hotkeySet,
        hotkey: TomoHotkeyInput(name: arguments[1], shortcut: arguments[2])
      ), json: json)
    case "clear", "reset":
      guard arguments.count == 2 else { throw CLIUsageError(CLIHelp.command("hotkeys")) }
      return request(TomoRequest(
        command: action == "clear" ? .hotkeyClear : .hotkeyReset,
        hotkey: TomoHotkeyInput(name: arguments[1])
      ), json: json)
    default:
      throw CLIUsageError(CLIHelp.command("hotkeys"))
    }
  }

  private static func request(_ request: TomoRequest, json: Bool) -> CLIInvocation {
    CLIInvocation(kind: .request(request), json: json, streamsPlainText: false)
  }
}

struct ArgumentCursor {
  private let arguments: [String]
  private var index = 0

  init(_ arguments: [String]) {
    self.arguments = arguments
  }

  mutating func next() -> String? {
    guard index < arguments.count else { return nil }
    defer { index += 1 }
    return arguments[index]
  }

  func peek() -> String? {
    index < arguments.count ? arguments[index] : nil
  }

  mutating func requiredValue(after option: String) throws -> String {
    guard let value = next() else {
      throw CLIUsageError("Option '\(option)' requires a value.")
    }
    return value
  }
}

private enum CLIAttachmentLoader {
  static func load(
    source: String,
    explicitMediaType: String?,
    stdinData: Data?
  ) throws -> TomoAttachmentInput {
    let data: Data
    let name: String
    if source == "-" {
      guard let stdinData, !stdinData.isEmpty else {
        throw CLIUsageError("'-a -' requires image data on standard input.")
      }
      data = stdinData
      name = "stdin"
    } else if let url = URL(string: source), ["http", "https"].contains(url.scheme?.lowercased()) {
      do {
        data = try Data(contentsOf: url, options: [.mappedIfSafe])
      } catch {
        throw CLIUsageError("Could not download attachment '\(source)': \(error.localizedDescription)")
      }
      name = url.lastPathComponent.isEmpty ? "attachment" : url.lastPathComponent
    } else {
      let url = URL(fileURLWithPath: source).standardizedFileURL
      do {
        data = try Data(contentsOf: url, options: [.mappedIfSafe])
      } catch {
        throw CLIUsageError("Could not read attachment '\(source)': \(error.localizedDescription)")
      }
      name = url.lastPathComponent
    }
    guard data.count <= 20 * 1_024 * 1_024 else {
      throw CLIUsageError("Attachment '\(name)' exceeds 20 MB.")
    }
    let mediaType = explicitMediaType ?? inferredMediaType(name: name, data: data)
    guard mediaType.lowercased().hasPrefix("image/") else {
      throw CLIUsageError("Attachment '\(name)' is not a supported image.")
    }
    return TomoAttachmentInput(name: name, mediaType: mediaType, data: data)
  }

  private static func inferredMediaType(name: String, data: Data) -> String {
    let ext = URL(fileURLWithPath: name).pathExtension.lowercased()
    let types = [
      "jpg": "image/jpeg", "jpeg": "image/jpeg", "png": "image/png",
      "gif": "image/gif", "webp": "image/webp", "heic": "image/heic",
      "heif": "image/heif", "tif": "image/tiff", "tiff": "image/tiff",
      "bmp": "image/bmp",
    ]
    if let type = types[ext] { return type }
    let bytes = Array(data.prefix(12))
    if bytes.starts(with: [0xFF, 0xD8, 0xFF]) { return "image/jpeg" }
    if bytes.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return "image/png" }
    if bytes.starts(with: [0x47, 0x49, 0x46, 0x38]) { return "image/gif" }
    if bytes.count >= 12,
       String(bytes: bytes[0 ..< 4], encoding: .ascii) == "RIFF",
       String(bytes: bytes[8 ..< 12], encoding: .ascii) == "WEBP" {
      return "image/webp"
    }
    return "application/octet-stream"
  }
}
