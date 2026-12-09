import Darwin
import Foundation

private enum ExitCode: Int32 {
  case failure = 1
  case usage = 2
}

private enum CompanionCLI {
  static func run() {
    do {
      let stdinData = isatty(STDIN_FILENO) == 0
        ? FileHandle.standardInput.readDataToEndOfFile()
        : nil
      let invocation = try CLIArgumentParser.parse(
        arguments: Array(CommandLine.arguments.dropFirst()),
        stdinData: stdinData
      )
      switch invocation.kind {
      case .help(let help):
        print(help)
      case .request(let request):
        try ChatExportTransfer.preflight(request)
        let exportWriter = try invocation.historyExport.map { try HistoryExportWriter(options: $0) }
        var finalResponse: TomoResponse?
        var output = CLIStreamOutput(streamAnswer: invocation.streamsPlainText, showThinking: invocation.showsThinking)
        defer { output.finish() }
        do {
          try sendLaunchingAppIfNeeded(request) { response in
            if let exportWriter, let conversation = response.conversation {
              try exportWriter.write(conversation)
              return
            }
            output.receive(response)
            if response.isFinal {
              finalResponse = response
            }
          }
        } catch {
          exportWriter?.abandon()
          throw error
        }
        guard var response = finalResponse else {
          exportWriter?.abandon()
          throw CompanionError.protocolFailure("Tomo did not send a final response.")
        }
        guard response.success else {
          exportWriter?.abandon()
          writeError(response.message ?? "Tomo command failed.")
          Darwin.exit(
            response.errorCode == "invalid_argument"
              ? ExitCode.usage.rawValue
              : ExitCode.failure.rawValue
          )
        }
        response = try ChatExportTransfer.install(response: response, for: request)
        if let exportWriter {
          let files = try exportWriter.finish()
          if case .directory(let directory) = invocation.historyExport?.destination {
            response.message = "\(response.message ?? "Exported.") Files are in \(directory.path)."
          } else if let file = files.first {
            response.message = "\(response.message ?? "Exported.") Wrote \(file.path)."
          } else {
            return
          }
        }
        if invocation.json {
          if let matches = response.historyMatches {
            response.historyMatches = matches.map { match in
              var match = match
              match.excerpt = match.plainExcerpt
              return match
            }
          }
          printJSON(response)
        } else if request.command == .historyShow, let conversation = response.conversation {
          print(HistoryExportRenderer.markdown(
            conversation,
            includeThinking: request.history?.includeThinking == true
          ), terminator: "")
        } else if request.command == .historySearch, let matches = response.historyMatches {
          print(HistoryTerminalOutput.matches(
            matches,
            grouped: request.history?.groupByConversation == true,
            highlight: isatty(STDOUT_FILENO) != 0
          ))
        } else if request.command == .historyList, let conversations = response.conversations {
          print(HistoryTerminalOutput.list(conversations))
        } else if request.command == .submitToUI {
          // The app owns this conversation; the terminal only acknowledges submission.
          if let message = response.message { print(message) }
        } else if !output.printedAnswer {
          printHuman(response)
        }
      }
    } catch let error as CLIUsageError {
      writeError("\(error.localizedDescription)\n\nRun 'tomo help' for usage.")
      Darwin.exit(ExitCode.usage.rawValue)
    } catch let error as CompanionError {
      writeError(error.localizedDescription)
      Darwin.exit(
        error.code == "invalid_argument" ? ExitCode.usage.rawValue : ExitCode.failure.rawValue
      )
    } catch {
      writeError(error.localizedDescription)
      Darwin.exit(ExitCode.failure.rawValue)
    }
  }

  private static func sendLaunchingAppIfNeeded(
    _ request: TomoRequest,
    onResponse: (TomoResponse) throws -> Void
  ) throws {
    do {
      try LocalSocketClient.stream(request, onResponse: onResponse)
      return
    } catch CompanionError.unavailable {
      try launchApp()
    }

    for _ in 0 ..< 50 {
      Thread.sleep(forTimeInterval: 0.1)
      do {
        try LocalSocketClient.stream(request, onResponse: onResponse)
        return
      } catch CompanionError.unavailable {
        continue
      }
    }
    throw CompanionError.unavailable("Tomo could not be started. Open it and try again.")
  }

  private static func launchApp() throws {
    let executable = try executableURL()
    let possibleApp = executable
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .deletingLastPathComponent()

    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
    if possibleApp.pathExtension == "app" {
      process.arguments = ["-g", possibleApp.path]
    } else {
      process.arguments = ["-g", "-b", "llc.wvlen.Tomo"]
    }
    try process.run()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else {
      throw CompanionError.unavailable(
        "Could not find Tomo. Install or open the app and try again."
      )
    }
  }

  private static func executableURL() throws -> URL {
    var size: UInt32 = 0
    _ = _NSGetExecutablePath(nil, &size)
    guard size > 0 else {
      throw CompanionError.unavailable("Could not determine the tomo executable path.")
    }
    var buffer = [CChar](repeating: 0, count: Int(size))
    let result = buffer.withUnsafeMutableBufferPointer { pointer in
      _NSGetExecutablePath(pointer.baseAddress, &size)
    }
    guard result == 0 else {
      throw CompanionError.unavailable("Could not determine the tomo executable path.")
    }
    let path = buffer.withUnsafeBufferPointer { pointer in
      String(cString: pointer.baseAddress!)
    }
    return URL(fileURLWithPath: path)
      .standardizedFileURL
      .resolvingSymlinksInPath()
  }

  private static func printJSON(_ response: TomoResponse) {
    do {
      let encoder = JSONEncoder.tomoCompanion
      encoder.outputFormatting.insert(.prettyPrinted)
      FileHandle.standardOutput.write(try encoder.encode(response))
      FileHandle.standardOutput.write(Data("\n".utf8))
    } catch {
      writeError("Could not encode JSON output: \(error.localizedDescription)")
      Darwin.exit(ExitCode.failure.rawValue)
    }
  }

  private static func printHuman(_ response: TomoResponse) {
    if let message = response.message { print(message) }
    if let inference = response.inference {
      print(inference.text)
      return
    }
    if let status = response.status {
      print("App: \(status.appName) \(status.version) (\(status.build))")
      print("Running: yes (pid \(status.processIdentifier))")
      print("Frontmost: \(status.isFrontmost ? "yes" : "no")")
      print("Visible: \(status.isVisible ? "yes" : "no")")
      print("Processing: \(status.isProcessing ? "yes" : "no")")
      if let model = status.selectedModel { print("Model: \(model)") }
      if let persona = status.selectedPersona { print("Persona: \(persona)") }
    }
    if let providers = response.providers {
      if providers.isEmpty { print("No providers configured.") }
      for provider in providers {
        let marker = provider.isSelected ? "*" : " "
        let key = provider.hasAPIKey ? "key configured" : "no key"
        print("\(marker) \(provider.identifier)  \(provider.baseURL)  (\(key))")
        for model in provider.models {
          let selected = provider.selectedModel == model ? "*" : "-"
          print("    \(selected) \(model)")
        }
      }
    }
    if let models = response.models {
      if models.isEmpty { print("No matching models configured.") }
      for model in models {
        print("\(model.isSelected ? "*" : " ") \(model.id)")
      }
    }
    if let personas = response.personas {
      if personas.isEmpty { print("No personas configured.") }
      for persona in personas {
        print("\(persona.isSelected ? "*" : " ") \(persona.name)  \(persona.id)")
        print("    \(persona.prompt.replacingOccurrences(of: "\n", with: " "))")
      }
    }
    if let settings = response.settings {
      for setting in settings { print("\(setting.key) = \(setting.value)") }
    }
    if let server = response.server {
      print("State: \(server.state)")
      print("Enabled: \(server.enabled ? "yes" : "no")")
      print("Endpoint: \(server.baseURL)")
      if let error = server.error { print("Error: \(error)") }
    }
    if let chat = response.chat {
      print("Processing: \(chat.isProcessing ? "yes" : "no")")
      print("Messages: \(chat.messages.count)")
      for item in chat.messages {
        print("[\(item.role)] \(item.content)")
      }
      if !chat.draft.isEmpty { print("[draft] \(chat.draft)") }
    }
    if let hotkeys = response.hotkeys {
      for hotkey in hotkeys { print("\(hotkey.name) = \(hotkey.shortcut ?? "none")") }
    }
  }

  private static func writeError(_ message: String) {
    FileHandle.standardError.write(Data("tomo: \(message)\n".utf8))
  }
}

CompanionCLI.run()
