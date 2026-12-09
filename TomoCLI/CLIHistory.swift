import Foundation

/// Parses `tomo history ...` into a request, plus export options the CLI applies locally.
enum CLIHistoryParser {
  private enum Option: String {
    case since, until, source, model, limit, role, thinking, conversations, raw, query, all,
      format, output, split, force
  }

  private static let filterOptions: Set<Option> = [.since, .until, .source, .model]

  static func parse(
    _ arguments: [String],
    json: Bool,
    now: Date = Date(),
    currentDirectory: String = FileManager.default.currentDirectoryPath
  ) throws -> CLIInvocation {
    var action = arguments.first ?? "list"
    var rest = Array(arguments.dropFirst())
    if action.hasPrefix("-") {
      action = "list"
      rest = arguments
    }

    var query = TomoHistoryQuery()
    var used = Set<Option>()
    var positional: [String] = []
    var force = false
    var export = HistoryExportOptions()
    var outputPath: String?
    var splitPath: String?
    var cursor = ArgumentCursor(rest)
    var parsingOptions = true

    while let argument = cursor.next() {
      guard parsingOptions else {
        positional.append(argument)
        continue
      }
      let option: Option
      switch argument {
      case "--":
        parsingOptions = false
        continue
      case "--since":
        option = .since
        query.since = try date(cursor.requiredValue(after: argument), now: now, isUpperBound: false)
      case "--until":
        option = .until
        query.until = try date(cursor.requiredValue(after: argument), now: now, isUpperBound: true)
      case "--source":
        option = .source
        let value = try cursor.requiredValue(after: argument).lowercased()
        guard let source = TomoHistorySource(rawValue: value) else {
          throw CLIUsageError("--source must be 'ui' or 'headless'.")
        }
        query.source = source
      case "--model", "-m":
        option = .model
        query.model = try cursor.requiredValue(after: argument)
      case "--limit", "-n":
        option = .limit
        let value = try cursor.requiredValue(after: argument)
        guard let limit = Int(value), limit > 0 else {
          throw CLIUsageError("--limit must be a positive number.")
        }
        query.limit = limit
      case "--role":
        option = .role
        let value = try cursor.requiredValue(after: argument).lowercased()
        guard ["user", "assistant", "system"].contains(value) else {
          throw CLIUsageError("--role must be user, assistant, or system.")
        }
        query.role = value
      case "--thinking":
        option = .thinking
        query.includeThinking = true
      case "--conversations":
        option = .conversations
        query.groupByConversation = true
      case "--raw":
        option = .raw
        query.raw = true
      case "--query", "-q":
        option = .query
        query.text = try cursor.requiredValue(after: argument)
      case "--all":
        option = .all
        query.all = true
      case "--format", "-f":
        option = .format
        let value = try cursor.requiredValue(after: argument).lowercased()
        let aliases = ["markdown": "md", "text": "txt", "jsonlines": "jsonl", "ndjson": "jsonl"]
        guard let format = TomoHistoryExportFormat(rawValue: aliases[value] ?? value) else {
          throw CLIUsageError("--format must be md, txt, json, jsonl, or openai.")
        }
        export.format = format
      case "--output", "-o":
        option = .output
        outputPath = try cursor.requiredValue(after: argument)
      case "--split":
        option = .split
        splitPath = try cursor.requiredValue(after: argument)
      case "--force":
        option = .force
        force = true
      default:
        if argument.count > 1, argument.hasPrefix("-") {
          throw CLIUsageError("Unknown history option '\(argument)'.")
        }
        positional.append(argument)
        continue
      }
      used.insert(option)
    }

    func allow(_ allowed: Set<Option>) throws {
      if let extra = used.subtracting(allowed).first {
        throw CLIUsageError(
          "'tomo history \(action)' doesn't take --\(extra.rawValue).\n\n\(CLIHelp.command("history"))"
        )
      }
    }

    let command: TomoCommand
    switch action {
    case "list":
      try allow(filterOptions.union([.limit]))
      guard positional.isEmpty else { throw CLIUsageError(CLIHelp.command("history")) }
      command = .historyList
    case "show":
      try allow([.thinking])
      guard positional.count <= 1 else {
        throw CLIUsageError("Usage: tomo history show [ID|last] [--thinking]")
      }
      query.identifiers = positional
      command = .historyShow
    case "search":
      try allow(filterOptions.union([.limit, .role, .thinking, .conversations, .raw]))
      let text = positional.joined(separator: " ")
      guard !text.trimmingCharacters(in: .whitespaces).isEmpty else {
        throw CLIUsageError("Usage: tomo history search QUERY [options]")
      }
      query.text = text
      command = .historySearch
    case "delete", "rm":
      try allow([.force])
      guard !positional.isEmpty else {
        throw CLIUsageError("Usage: tomo history delete ID... --force")
      }
      query.identifiers = positional
      command = .historyDelete
    case "export":
      try allow(filterOptions.union([
        .limit, .role, .thinking, .raw, .query, .all, .format, .output, .split, .force,
      ]))
      query.identifiers = positional
      let selections = [!positional.isEmpty, query.text != nil, query.all].filter { $0 }.count
      guard selections <= 1 else {
        throw CLIUsageError("Choose one of: conversation IDs, --query, or --all.")
      }
      if (!positional.isEmpty || query.all), query.hasFilters {
        throw CLIUsageError("Filters apply with --query or on their own, not with IDs or --all.")
      }
      guard selections == 1 || query.hasFilters else {
        throw CLIUsageError(
          "Choose what to export: conversation IDs, --query, filters such as --since 1w, or --all."
        )
      }
      if query.text == nil, query.role != nil || query.raw {
        throw CLIUsageError("--role and --raw apply only with --query.")
      }
      if outputPath != nil, splitPath != nil {
        throw CLIUsageError("Use either -o or --split, not both.")
      }
      if let outputPath {
        export.destination = .file(absoluteURL(outputPath, in: currentDirectory))
      } else if let splitPath {
        export.destination = .directory(absoluteURL(splitPath, in: currentDirectory))
      } else if json {
        throw CLIUsageError("Exports to stdout are already data; use -f json instead of --json.")
      }
      export.includeThinking = query.includeThinking
      export.force = force
      export.expectsSingleConversation = positional.count == 1
      command = .historyExport
    default:
      throw CLIUsageError(CLIHelp.command("history"))
    }

    return CLIInvocation(
      kind: .request(TomoRequest(command: command, force: force, history: query)),
      json: json,
      streamsPlainText: false,
      historyExport: command == .historyExport ? export : nil
    )
  }

  /// Accepts `YYYY-MM-DD` (local), ISO 8601 times, and spans such as `30m`, `2h`, `3d`, `2w`.
  /// A bare date used as an upper bound includes that whole day.
  static func date(_ value: String, now: Date, isUpperBound: Bool) throws -> Date {
    let trimmed = value.trimmingCharacters(in: .whitespaces).lowercased()
    if let unit = trimmed.last, let amount = Int(trimmed.dropLast()), amount >= 0 {
      let seconds: Double? = switch unit {
      case "m": 60
      case "h": 3_600
      case "d": 86_400
      case "w": 604_800
      default: nil
      }
      if let seconds { return now.addingTimeInterval(-Double(amount) * seconds) }
    }

    let day = DateFormatter()
    day.locale = Locale(identifier: "en_US_POSIX")
    day.timeZone = .current
    day.dateFormat = "yyyy-MM-dd"
    if trimmed.count == 10, let start = day.date(from: trimmed) {
      return isUpperBound
        ? Calendar.current.date(byAdding: .day, value: 1, to: start)!.addingTimeInterval(-0.001)
        : start
    }

    let iso = ISO8601DateFormatter()
    if let date = iso.date(from: value) { return date }
    iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    if let date = iso.date(from: value) { return date }
    throw CLIUsageError(
      "Couldn't read the date '\(value)'. Use YYYY-MM-DD, an ISO 8601 time, or a span such as 3d."
    )
  }

  private static func absoluteURL(_ path: String, in directory: String) -> URL {
    let expanded = (path as NSString).expandingTildeInPath
    if expanded.hasPrefix("/") { return URL(fileURLWithPath: expanded).standardizedFileURL }
    return URL(
      fileURLWithPath: expanded,
      relativeTo: URL(fileURLWithPath: directory, isDirectory: true)
    ).standardizedFileURL
  }
}

/// Human-readable history output for the terminal.
enum HistoryTerminalOutput {
  static func list(_ conversations: [TomoConversationSummary], timeZone: TimeZone = .current) -> String {
    guard !conversations.isEmpty else { return "No saved conversations match." }
    return conversations.map { summary in
      let marker = summary.isCurrent ? "*" : " "
      let count = summary.messageCount == 1 ? "1 msg " : "\(summary.messageCount) msgs"
      return "\(marker) \(summary.id.prefix(8))  \(stamp(summary.updatedAt, timeZone))  "
        + "\(summary.source.rawValue.padding(toLength: 8, withPad: " ", startingAt: 0))  "
        + "\(count.leftPadded(to: 8))  \(summary.title)"
    }.joined(separator: "\n")
  }

  static func matches(
    _ matches: [TomoHistoryMatch],
    grouped: Bool,
    highlight: Bool,
    timeZone: TimeZone = .current
  ) -> String {
    guard !matches.isEmpty else { return "No matches." }
    return matches.map { match in
      let label = grouped
        ? (match.matchCount == 1 ? "1 match" : "\(match.matchCount) matches")
        : match.role
      let excerpt = (highlight
        ? match.excerpt
          .replacingOccurrences(of: TomoHistoryMatch.highlightStart, with: "\u{1B}[1m")
          .replacingOccurrences(of: TomoHistoryMatch.highlightEnd, with: "\u{1B}[0m")
        : match.plainExcerpt)
        .split(whereSeparator: \.isNewline).joined(separator: " ")
      return "\(match.conversationID.prefix(8))  \(stamp(match.timestamp, timeZone))  "
        + "\(label.padding(toLength: 10, withPad: " ", startingAt: 0))  \(match.conversationTitle)\n"
        + "    \(excerpt)"
    }.joined(separator: "\n\n")
  }

  private static func stamp(_ date: Date, _ timeZone: TimeZone) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = timeZone
    formatter.dateFormat = "yyyy-MM-dd HH:mm"
    return formatter.string(from: date)
  }
}

private extension String {
  func leftPadded(to length: Int) -> String {
    count >= length ? self : String(repeating: " ", count: length - count) + self
  }
}
