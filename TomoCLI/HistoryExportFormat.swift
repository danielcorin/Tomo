import Foundation

public enum TomoHistoryExportFormat: String, CaseIterable, Sendable {
  case md
  case txt
  case json
  case jsonl
  case openai

  var fileExtension: String {
    switch self {
    case .md: return "md"
    case .txt: return "txt"
    case .json: return "json"
    case .jsonl, .openai: return "jsonl"
    }
  }
}

/// Turns saved conversations into export formats. Shared by the app and the CLI so tests cover one implementation.
enum HistoryExportRenderer {
  static func render(
    _ conversation: TomoConversationInfo,
    format: TomoHistoryExportFormat,
    includeThinking: Bool,
    timeZone: TimeZone = .current
  ) throws -> String {
    switch format {
    case .md: return markdown(conversation, includeThinking: includeThinking, timeZone: timeZone)
    case .txt: return text(conversation, includeThinking: includeThinking)
    case .json: return try json(conversation, includeThinking: includeThinking)
    case .jsonl: return try jsonLines(conversation)
    case .openai: return try openAI(conversation)
    }
  }

  // MARK: Markdown

  static func markdown(
    _ conversation: TomoConversationInfo,
    includeThinking: Bool,
    timeZone: TimeZone = .current
  ) -> String {
    let summary = conversation.summary
    var lines: [String] = []
    lines.append("# \(summary.title.isEmpty ? "Conversation" : summary.title)")
    lines.append("")
    lines.append("- **Date:** \(formatted(summary.createdAt, "yyyy-MM-dd HH:mm", timeZone))")
    lines.append("- **Source:** \(summary.source == .ui ? "Tomo app" : "tomo CLI")")
    let models = modelNames(conversation)
    if !models.isEmpty {
      lines.append("- **Model:** \(models.joined(separator: ", "))")
    }
    if let persona = conversation.messages.lazy.compactMap(\.personaName).first {
      lines.append("- **Persona:** \(persona)")
    }
    lines.append("- **Conversation:** \(summary.id)")
    lines.append("")
    lines.append("---")

    for message in conversation.messages {
      lines.append("")
      lines.append("### \(roleTitle(message.role))")
      lines.append("*\(formatted(message.timestamp, "HH:mm:ss", timeZone))*")

      if includeThinking, let thinking = message.thinking, !thinking.isEmpty {
        lines.append("")
        lines.append("<details><summary>Thinking</summary>")
        lines.append("")
        lines.append(thinking)
        lines.append("")
        lines.append("</details>")
      }
      for captured in message.capturedTexts {
        let fence = codeFence(for: captured.text)
        lines.append("")
        lines.append("**Captured from \(captured.sourceApp):**")
        lines.append(fence)
        lines.append(captured.text)
        lines.append(fence)
      }
      if !message.content.isEmpty {
        lines.append("")
        lines.append(message.content)
      }
      if message.imageCount > 0 {
        lines.append("")
        lines.append("*(\(imageNote(message.imageCount)))*")
      }
      if message.wasTruncated {
        lines.append("")
        lines.append("*(truncated)*")
      }
      if let error = message.error {
        lines.append("")
        lines.append("**Error:** \(error)")
      }
      lines.append("")
      lines.append("---")
    }
    return lines.joined(separator: "\n") + "\n"
  }

  // MARK: Plain text

  static func text(_ conversation: TomoConversationInfo, includeThinking: Bool) -> String {
    let blocks = conversation.messages.map { message -> String in
      var parts: [String] = ["\(roleTitle(message.role)):"]
      if includeThinking, let thinking = message.thinking, !thinking.isEmpty {
        parts.append("[Thinking]\n\(thinking)\n[/Thinking]")
      }
      for captured in message.capturedTexts {
        parts.append("[Captured from \(captured.sourceApp)]\n\(captured.text)")
      }
      if !message.content.isEmpty { parts.append(message.content) }
      if message.imageCount > 0 { parts.append("[\(imageNote(message.imageCount))]") }
      if message.wasTruncated { parts.append("[truncated]") }
      if let error = message.error { parts.append("[Error: \(error)]") }
      return parts.joined(separator: "\n")
    }
    return blocks.joined(separator: "\n\n") + "\n"
  }

  // MARK: JSON

  static func json(_ conversation: TomoConversationInfo, includeThinking: Bool) throws -> String {
    let encoder = JSONEncoder.tomoCompanion
    encoder.outputFormatting.insert(.prettyPrinted)
    let data = try encoder.encode(withThinking(conversation, includeThinking))
    return String(decoding: data, as: UTF8.self)
  }

  private struct MessageLine: Encodable {
    let conversationID: String
    let conversationTitle: String
    let source: TomoHistorySource
    let id: String
    let role: String
    let content: String
    let timestamp: Date
    let model: String?
    let personaName: String?
    let wasTruncated: Bool
    let error: String?
    let imageCount: Int
    let capturedTexts: [TomoCapturedText]
  }

  static func jsonLines(_ conversation: TomoConversationInfo) throws -> String {
    let encoder = JSONEncoder.tomoCompanion
    let summary = conversation.summary
    return try conversation.messages.map { message in
      let line = MessageLine(
        conversationID: summary.id,
        conversationTitle: summary.title,
        source: summary.source,
        id: message.id,
        role: message.role,
        content: message.content,
        timestamp: message.timestamp,
        model: message.model,
        personaName: message.personaName,
        wasTruncated: message.wasTruncated,
        error: message.error,
        imageCount: message.imageCount,
        capturedTexts: message.capturedTexts
      )
      return String(decoding: try encoder.encode(line), as: UTF8.self) + "\n"
    }.joined()
  }

  // MARK: OpenAI messages

  private struct OpenAIConversation: Encodable {
    struct Message: Encodable {
      let role: String
      let content: String
    }

    let messages: [Message]
  }

  /// One line in the shape of a chat-completions `messages` list, with captured text folded in as Tomo sends it.
  static func openAI(_ conversation: TomoConversationInfo) throws -> String {
    let messages = conversation.messages.compactMap { message -> OpenAIConversation.Message? in
      guard message.error == nil else { return nil }
      let content: String
      if message.role == "user", !message.capturedTexts.isEmpty {
        content = ([message.content] + message.capturedTexts.map(capturedTextElement))
          .filter { !$0.isEmpty }
          .joined(separator: "\n\n")
          .trimmingCharacters(in: .whitespacesAndNewlines)
      } else {
        content = message.content
      }
      // A response stopped during thinking has no answer to replay.
      if message.role == "assistant", content.isEmpty { return nil }
      return OpenAIConversation.Message(role: message.role, content: content)
    }
    let data = try JSONEncoder.tomoCompanion.encode(OpenAIConversation(messages: messages))
    return String(decoding: data, as: UTF8.self) + "\n"
  }

  static func capturedTextElement(_ captured: TomoCapturedText) -> String {
    "<captured_text><source_app>\(xmlEscape(captured.sourceApp))</source_app>"
      + "<content>\(xmlEscape(captured.text))</content></captured_text>"
  }

  static func xmlEscape(_ value: String) -> String {
    value
      .replacingOccurrences(of: "&", with: "&amp;")
      .replacingOccurrences(of: "<", with: "&lt;")
      .replacingOccurrences(of: ">", with: "&gt;")
  }

  // MARK: Helpers

  static func fileName(
    for summary: TomoConversationSummary,
    format: TomoHistoryExportFormat,
    timeZone: TimeZone = .current
  ) -> String {
    let date = formatted(summary.createdAt, "yyyy-MM-dd", timeZone)
    let shortID = String(summary.id.prefix(8))
    return "\(date)-\(shortID)-\(slug(summary.title)).\(format.fileExtension)"
  }

  static func slug(_ title: String) -> String {
    let words = title.lowercased()
      .folding(options: .diacriticInsensitive, locale: nil)
      .split(whereSeparator: { !($0.isASCII && ($0.isLetter || $0.isNumber)) })
    var slug = ""
    for word in words {
      let candidate = slug.isEmpty ? String(word) : slug + "-" + word
      if candidate.count > 40 { break }
      slug = candidate
    }
    if slug.isEmpty, let first = words.first { slug = String(first.prefix(40)) }
    return slug.isEmpty ? "conversation" : slug
  }

  private static func withThinking(
    _ conversation: TomoConversationInfo,
    _ includeThinking: Bool
  ) -> TomoConversationInfo {
    guard !includeThinking else { return conversation }
    var copy = conversation
    for index in copy.messages.indices { copy.messages[index].thinking = nil }
    return copy
  }

  private static func modelNames(_ conversation: TomoConversationInfo) -> [String] {
    var seen = Set<String>()
    return conversation.messages.compactMap(\.model).filter { !$0.isEmpty && seen.insert($0).inserted }
  }

  private static func roleTitle(_ role: String) -> String {
    switch role {
    case "user": return "User"
    case "assistant": return "Assistant"
    case "system": return "System"
    default: return role.capitalized
    }
  }

  private static func imageNote(_ count: Int) -> String {
    count == 1 ? "1 image not saved" : "\(count) images not saved"
  }

  private static func codeFence(for text: String) -> String {
    var fence = "```"
    while text.contains(fence) { fence += "`" }
    return fence
  }

  private static func formatted(_ date: Date, _ format: String, _ timeZone: TimeZone) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = timeZone
    formatter.dateFormat = format
    return formatter.string(from: date)
  }
}

enum HistoryExportDestination: Equatable {
  case standardOutput
  case file(URL)
  case directory(URL)
}

struct HistoryExportOptions: Equatable {
  var format: TomoHistoryExportFormat = .md
  var destination: HistoryExportDestination = .standardOutput
  var includeThinking = false
  var force = false
  /// A single conversation exports as a JSON object rather than an array.
  var expectsSingleConversation = false
}

/// Writes conversations as they stream in from the app. A file export is written beside its
/// destination and moved into place only when every conversation has arrived.
final class HistoryExportWriter {
  private let options: HistoryExportOptions
  private let standardOutput: FileHandle
  private let timeZone: TimeZone
  private var partialURL: URL?
  private var partialHandle: FileHandle?
  private(set) var conversationCount = 0
  private(set) var writtenFiles: [URL] = []

  init(
    options: HistoryExportOptions,
    standardOutput: FileHandle = .standardOutput,
    timeZone: TimeZone = .current
  ) throws {
    self.options = options
    self.standardOutput = standardOutput
    self.timeZone = timeZone
    try Self.preflight(options)
  }

  static func preflight(_ options: HistoryExportOptions) throws {
    let fileManager = FileManager.default
    var isDirectory: ObjCBool = false
    switch options.destination {
    case .standardOutput:
      break
    case .file(let url):
      if fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory) {
        if isDirectory.boolValue {
          throw CompanionError.invalidArgument(
            "'\(url.path)' is a folder. Use --split to write one file per conversation."
          )
        }
        if !options.force {
          throw CompanionError.invalidArgument(
            "'\(url.path)' already exists. Pass --force to replace it."
          )
        }
      }
    case .directory(let url):
      if fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory),
         !isDirectory.boolValue
      {
        throw CompanionError.invalidArgument("'\(url.path)' exists and is not a folder.")
      }
    }
  }

  func write(_ conversation: TomoConversationInfo) throws {
    defer { conversationCount += 1 }
    let body = try HistoryExportRenderer.render(
      conversation,
      format: options.format,
      includeThinking: options.includeThinking,
      timeZone: timeZone
    )
    if case .directory(let directory) = options.destination {
      try writeSplitFile(body, for: conversation.summary, in: directory)
      return
    }
    try emit(separator(beforeIndex: conversationCount) + indentedIfInArray(body))
  }

  /// Completes the output. Returns the files written, empty for standard output.
  @discardableResult
  func finish() throws -> [URL] {
    if options.format == .json, !options.expectsSingleConversation, !isSplit {
      try emit(conversationCount == 0 ? "[]\n" : "\n]\n")
    }
    if let partialURL, case .file(let destination) = options.destination {
      try partialHandle?.close()
      partialHandle = nil
      if FileManager.default.fileExists(atPath: destination.path) {
        _ = try FileManager.default.replaceItemAt(destination, withItemAt: partialURL)
      } else {
        try FileManager.default.moveItem(at: partialURL, to: destination)
      }
      self.partialURL = nil
      writtenFiles = [destination]
    }
    return writtenFiles
  }

  /// Removes an unfinished file export.
  func abandon() {
    try? partialHandle?.close()
    partialHandle = nil
    if let partialURL { try? FileManager.default.removeItem(at: partialURL) }
    partialURL = nil
  }

  private var isSplit: Bool {
    if case .directory = options.destination { return true }
    return false
  }

  private func separator(beforeIndex index: Int) -> String {
    switch options.format {
    case .md: return index == 0 ? "" : "\n"
    case .txt: return index == 0 ? "" : "\n========================================\n\n"
    case .json:
      if options.expectsSingleConversation { return "" }
      return index == 0 ? "[\n" : ",\n"
    case .jsonl, .openai: return ""
    }
  }

  private func indentedIfInArray(_ body: String) -> String {
    guard options.format == .json else { return body }
    if options.expectsSingleConversation { return body + "\n" }
    return body.split(separator: "\n", omittingEmptySubsequences: false)
      .map { "  " + $0 }
      .joined(separator: "\n")
  }

  private func emit(_ string: String) throws {
    let data = Data(string.utf8)
    switch options.destination {
    case .standardOutput:
      try standardOutput.write(contentsOf: data)
    case .file(let destination):
      if partialHandle == nil {
        let directory = destination.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let partial = directory.appendingPathComponent(
          ".\(destination.lastPathComponent).\(UUID().uuidString.prefix(8)).partial"
        )
        guard FileManager.default.createFile(atPath: partial.path, contents: nil) else {
          throw CompanionError.unavailable("Could not write '\(partial.path)'.")
        }
        partialURL = partial
        partialHandle = try FileHandle(forWritingTo: partial)
      }
      try partialHandle?.write(contentsOf: data)
    case .directory:
      break
    }
  }

  private func writeSplitFile(
    _ body: String,
    for summary: TomoConversationSummary,
    in directory: URL
  ) throws {
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let url = directory.appendingPathComponent(
      HistoryExportRenderer.fileName(for: summary, format: options.format, timeZone: timeZone)
    )
    if FileManager.default.fileExists(atPath: url.path), !options.force {
      throw CompanionError.invalidArgument(
        "'\(url.path)' already exists. Pass --force to replace it."
      )
    }
    let contents = options.format == .json ? body + "\n" : body
    try Data(contents.utf8).write(to: url, options: .atomic)
    writtenFiles.append(url)
  }
}
