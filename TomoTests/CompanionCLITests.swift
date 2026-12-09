import Darwin
import Foundation
import XCTest

@testable import Tomo

final class CompanionCLITests: XCTestCase {
  private let validPNG = Data(base64Encoded:
    "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="
  )!

  private func makeTemporaryDirectory() throws -> URL {
    // Signed test hosts need a sandbox-writable location. Keep the random
    // component short enough for Darwin's Unix-domain socket path limit.
    var template = FileManager.default.temporaryDirectory
      .appendingPathComponent("tomo-cli-XXXXXX").path.utf8CString
    let path = try template.withUnsafeMutableBufferPointer { buffer in
      let directory = try XCTUnwrap(mkdtemp(buffer.baseAddress!))
      return String(cString: directory)
    }
    let directory = URL(fileURLWithPath: path, isDirectory: true)
    addTeardownBlock { try FileManager.default.removeItem(at: directory) }
    return directory
  }

  func testRequestAndResponseRoundTrip() throws {
    let request = TomoRequest(command: .status)
    let requestData = try JSONEncoder.tomoCompanion.encode(request)
    let decodedRequest = try JSONDecoder.tomoCompanion.decode(TomoRequest.self, from: requestData)

    XCTAssertEqual(decodedRequest.id, request.id)
    XCTAssertEqual(decodedRequest.command, .status)

    let status = TomoStatus(
      appName: "Tomo",
      version: "1.2.3",
      build: "45",
      processIdentifier: 123,
      isFrontmost: true,
      isVisible: true
    )
    let response = TomoResponse(id: request.id, success: true, status: status)
    let responseData = try JSONEncoder.tomoCompanion.encode(response)
    let decodedResponse = try JSONDecoder.tomoCompanion.decode(
      TomoResponse.self, from: responseData)

    XCTAssertEqual(decodedResponse.id, request.id)
    XCTAssertTrue(decodedResponse.success)
    XCTAssertEqual(decodedResponse.status, status)
  }

  func testPromptRequestRoundTripIncludesImagesAndOptions() throws {
    let attachment = TomoAttachmentInput(
      name: "pixel.png",
      mediaType: "image/png",
      data: Data([0x89, 0x50, 0x4E, 0x47])
    )
    let prompt = TomoPromptInput(
      text: "Describe this",
      attachments: [attachment],
      model: "openai/gpt-4o-mini",
      persona: "Reviewer",
      systemPrompt: "Be concise",
      stream: true,
      options: ["temperature": "0.2"]
    )
    let request = TomoRequest(command: .prompt, prompt: prompt)
    let data = try JSONEncoder.tomoCompanion.encode(request)
    let decoded = try JSONDecoder.tomoCompanion.decode(TomoRequest.self, from: data)

    XCTAssertEqual(decoded.prompt, prompt)
  }

  func testLocalSocketRoundTrip() async throws {
    let directory = try makeTemporaryDirectory()
    let path = directory.appendingPathComponent("tomo.sock").path
    let server = LocalSocketServer(path: path) { request in
      TomoResponse(id: request.id, success: true, message: request.command.rawValue)
    }

    try server.start()
    defer {
      server.stop()
    }

    let request = TomoRequest(command: .show)
    let response = try LocalSocketClient.send(request, path: path)

    XCTAssertEqual(response.id, request.id)
    XCTAssertTrue(response.success)
    XCTAssertEqual(response.message, "show")
  }

  func testSecondServerCannotStealAnActiveSocket() async throws {
    let directory = try makeTemporaryDirectory()
    let path = directory.appendingPathComponent("tomo.sock").path
    let firstServer = LocalSocketServer(path: path) { request in
      TomoResponse(id: request.id, success: true, message: "first")
    }
    let secondServer = LocalSocketServer(path: path) { request in
      TomoResponse(id: request.id, success: true, message: "second")
    }

    try firstServer.start()
    defer {
      secondServer.stop()
      firstServer.stop()
    }

    XCTAssertThrowsError(try secondServer.start()) { error in
      XCTAssertEqual((error as? CompanionError)?.code, "unavailable")
    }

    secondServer.stop()
    let request = TomoRequest(command: .status)
    let response = try LocalSocketClient.send(request, path: path)

    XCTAssertTrue(response.success)
    XCTAssertEqual(response.message, "first")
  }

  func testLocalSocketStreamsMultipleFrames() throws {
    let directory = try makeTemporaryDirectory()
    let path = directory.appendingPathComponent("tomo.sock").path
    let server = LocalSocketServer(path: path, streamingHandler: { request in
      AsyncThrowingStream { continuation in
        continuation.yield(TomoResponse(
          id: request.id,
          success: true,
          outputChunk: "hel",
          isFinal: false
        ))
        continuation.yield(TomoResponse(
          id: request.id,
          success: true,
          inference: TomoInferenceResult(
            text: "hello",
            model: "test/model",
            provider: "Test",
            persona: nil,
            durationMilliseconds: 1,
            inputTokens: 1,
            outputTokens: 1
          )
        ))
        continuation.finish()
      }
    })

    try server.start()
    defer {
      server.stop()
    }

    var responses: [TomoResponse] = []
    try LocalSocketClient.stream(TomoRequest(command: .prompt), path: path) {
      responses.append($0)
    }

    XCTAssertEqual(responses.count, 2)
    XCTAssertEqual(responses[0].outputChunk, "hel")
    XCTAssertFalse(responses[0].isFinal)
    XCTAssertEqual(responses[1].inference?.text, "hello")
    XCTAssertTrue(responses[1].isFinal)
  }

  func testChatExportTransferMovesStagedExportToRequestedDestination() throws {
    let base = try makeTemporaryDirectory()
    let stagingRoot = base.appendingPathComponent("staging", isDirectory: true)
    let stagedExport = stagingRoot.appendingPathComponent(UUID().uuidString, isDirectory: true)
    let destination = base.appendingPathComponent("result", isDirectory: true)
    try FileManager.default.createDirectory(at: stagedExport, withIntermediateDirectories: true)
    try Data("# Export".utf8).write(
      to: stagedExport.appendingPathComponent("conversation.md")
    )

    let request = TomoRequest(command: .chatExport, path: destination.path)
    let response = TomoResponse(
      id: request.id,
      success: true,
      chatExport: TomoChatExportInfo(stagingPath: stagedExport.path)
    )
    let installed = try ChatExportTransfer.install(
      response: response,
      for: request,
      stagingRoot: stagingRoot
    )

    XCTAssertEqual(installed.message, destination.path)
    XCTAssertNil(installed.chatExport)
    XCTAssertEqual(
      try String(contentsOf: destination.appendingPathComponent("conversation.md")),
      "# Export"
    )
    XCTAssertFalse(FileManager.default.fileExists(atPath: stagedExport.path))
  }

  func testChatExportTransferRequiresForceAndMergesSafely() throws {
    let base = try makeTemporaryDirectory()
    let stagingRoot = base.appendingPathComponent("staging", isDirectory: true)
    let stagedExport = stagingRoot.appendingPathComponent(UUID().uuidString, isDirectory: true)
    let stagedImages = stagedExport.appendingPathComponent("images", isDirectory: true)
    let destination = base.appendingPathComponent("result", isDirectory: true)
    let destinationImages = destination.appendingPathComponent("images", isDirectory: true)
    try FileManager.default.createDirectory(at: stagedImages, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: destinationImages, withIntermediateDirectories: true)
    try Data("new".utf8).write(to: stagedExport.appendingPathComponent("conversation.md"))
    try Data("image".utf8).write(to: stagedImages.appendingPathComponent("001-user.png"))
    try Data("old".utf8).write(to: destination.appendingPathComponent("conversation.md"))
    try Data("keep".utf8).write(to: destination.appendingPathComponent("keep.txt"))

    XCTAssertThrowsError(try ChatExportTransfer.preflight(
      TomoRequest(command: .chatExport, path: destination.path)
    ))

    let request = TomoRequest(command: .chatExport, path: destination.path, force: true)
    let response = TomoResponse(
      id: request.id,
      success: true,
      chatExport: TomoChatExportInfo(stagingPath: stagedExport.path)
    )
    _ = try ChatExportTransfer.install(
      response: response,
      for: request,
      stagingRoot: stagingRoot
    )

    XCTAssertEqual(
      try String(contentsOf: destination.appendingPathComponent("conversation.md")),
      "new"
    )
    XCTAssertEqual(
      try String(contentsOf: destinationImages.appendingPathComponent("001-user.png")),
      "image"
    )
    XCTAssertEqual(
      try String(contentsOf: destination.appendingPathComponent("keep.txt")),
      "keep"
    )
  }

  func testDefaultPromptCombinesStdinAndArguments() throws {
    let invocation = try CLIArgumentParser.parse(
      arguments: ["explain", "this", "-m", "openai/gpt-4o-mini", "--no-stream"],
      stdinData: Data("let value = 1".utf8)
    )
    guard case .request(let request) = invocation.kind else {
      return XCTFail("Expected a request")
    }

    XCTAssertEqual(request.command, .prompt)
    XCTAssertEqual(request.prompt?.text, "let value = 1\n\nexplain this")
    XCTAssertEqual(request.prompt?.model, "openai/gpt-4o-mini")
    XCTAssertEqual(request.prompt?.stream, false)
  }

  func testUIPromptParsesPersonaSystemAndImageFromStdin() throws {
    let image = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
    let invocation = try CLIArgumentParser.parse(
      arguments: ["ui", "describe", "-p", "Reviewer", "-s", "One sentence", "-a", "-"],
      stdinData: image
    )
    guard case .request(let request) = invocation.kind else {
      return XCTFail("Expected a request")
    }

    XCTAssertEqual(request.command, .submitToUI)
    XCTAssertEqual(request.prompt?.mode, .ui)
    XCTAssertEqual(request.prompt?.text, "describe")
    XCTAssertEqual(request.prompt?.persona, "Reviewer")
    XCTAssertEqual(request.prompt?.attachments.first?.mediaType, "image/png")
    XCTAssertEqual(request.prompt?.attachments.first?.data, image)
  }

  func testInferenceRequestRoutesTextImageSystemModelAndOptions() throws {
    let provider = Provider(
      name: "Test Provider",
      baseURL: "https://example.com/v1",
      models: ["vision-model"],
      selectedModel: "vision-model"
    )
    let configuration = LocalAPIProviderConfiguration(
      providerName: provider.name,
      upstreamModel: "vision-model",
      apiKey: "test-secret",
      chatCompletionsURL: URL(string: "https://example.com/v1/chat/completions")!
    )
    let resolved = TomoResolvedModel(
      identifier: "test-provider/vision-model",
      provider: provider,
      model: "vision-model",
      configuration: configuration
    )
    let image = validPNG
    let prompt = TomoPromptInput(
      text: "Describe this",
      attachments: [TomoAttachmentInput(name: "pixel.png", mediaType: "image/png", data: image)],
      stream: false,
      options: ["temperature": "0.2", "seed": "7"]
    )

    let request = try TomoInferenceService.makeRequest(
      prompt: prompt,
      resolvedModel: resolved,
      systemPrompt: "Act as a reviewer."
    )
    let body = try XCTUnwrap(
      JSONSerialization.jsonObject(with: try XCTUnwrap(request.httpBody)) as? [String: Any]
    )
    let messages = try XCTUnwrap(body["messages"] as? [[String: Any]])
    let userContent = try XCTUnwrap(messages[1]["content"] as? [[String: Any]])
    let imagePayload = try XCTUnwrap(userContent[1]["image_url"] as? [String: Any])

    XCTAssertEqual(request.url?.absoluteString, "https://example.com/v1/chat/completions")
    XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer test-secret")
    XCTAssertEqual(body["model"] as? String, "vision-model")
    XCTAssertEqual(body["stream"] as? Bool, false)
    XCTAssertEqual((body["temperature"] as? NSNumber)?.doubleValue, 0.2)
    XCTAssertEqual((body["seed"] as? NSNumber)?.intValue, 7)
    XCTAssertEqual(messages[0]["role"] as? String, "system")
    XCTAssertEqual(messages[0]["content"] as? String, "Act as a reviewer.")
    XCTAssertEqual(userContent[0]["text"] as? String, "Describe this")
    XCTAssertEqual(
      imagePayload["url"] as? String,
      "data:image/png;base64,\(image.base64EncodedString())"
    )
  }

  func testPromptRejectsModeSpecificAndConflictingOptions() throws {
    XCTAssertThrowsError(try CLIArgumentParser.parse(
      arguments: ["hello", "--new"],
      stdinData: nil
    ))
    XCTAssertThrowsError(try CLIArgumentParser.parse(
      arguments: ["ui", "hello", "--option", "temperature", "0.2"],
      stdinData: nil
    ))
    XCTAssertThrowsError(try CLIArgumentParser.parse(
      arguments: ["hello", "--persona", "Reviewer", "--no-persona"],
      stdinData: nil
    ))
    XCTAssertThrowsError(try CLIArgumentParser.parse(
      arguments: ["hello", "-a", "-", "-a", "-"],
      stdinData: validPNG
    ))
    XCTAssertThrowsError(try CLIArgumentParser.parse(
      arguments: ["providers", "add", "--api-key", "secret", "--api-key-stdin"],
      stdinData: Data("other-secret".utf8)
    ))
    XCTAssertThrowsError(try CLIArgumentParser.parse(
      arguments: ["personas", "create", "Reviewer", "--prompt", "one", "--prompt-file", "/missing"],
      stdinData: nil
    ))
  }

  func testGlobalFlagsStopAtPromptDelimiter() throws {
    let jsonInvocation = try CLIArgumentParser.parse(
      arguments: ["--", "--json"],
      stdinData: nil
    )
    guard case .request(let jsonRequest) = jsonInvocation.kind else {
      return XCTFail("Expected a prompt request")
    }
    XCTAssertFalse(jsonInvocation.json)
    XCTAssertEqual(jsonRequest.prompt?.text, "--json")

    let helpInvocation = try CLIArgumentParser.parse(
      arguments: ["prompt", "--", "--help"],
      stdinData: nil
    )
    guard case .request(let helpRequest) = helpInvocation.kind else {
      return XCTFail("Expected a prompt request")
    }
    XCTAssertEqual(helpRequest.prompt?.text, "--help")
  }

  func testChatExportResolvesPathInCLICurrentDirectory() throws {
    let invocation = try CLIArgumentParser.parse(
      arguments: ["chat", "export", "relative-export"],
      stdinData: nil
    )
    guard case .request(let request) = invocation.kind else {
      return XCTFail("Expected an export request")
    }
    let expected = URL(
      fileURLWithPath: FileManager.default.currentDirectoryPath,
      isDirectory: true
    ).appendingPathComponent("relative-export").standardizedFileURL.path
    XCTAssertEqual(request.path, expected)
  }

  func testSettingsTabsAreCanonicalAndPortsAreValidated() throws {
    let invocation = try CLIArgumentParser.parse(arguments: ["settings", "api"], stdinData: nil)
    guard case .request(let request) = invocation.kind else {
      return XCTFail("Expected a settings request")
    }
    XCTAssertEqual(request.value, "API")

    XCTAssertThrowsError(try CLIArgumentParser.parse(
      arguments: ["settings", "missing"],
      stdinData: nil
    ))
    for port in [1, 1023, 65_536] {
      XCTAssertThrowsError(try CLIArgumentParser.parse(
        arguments: ["server", "start", "--port", String(port)],
        stdinData: nil
      ))
    }
  }

  func testInferenceRequestRejectsInvalidImageBytes() throws {
    let provider = Provider(
      name: "Test Provider",
      baseURL: "https://example.com/v1",
      models: ["vision-model"],
      selectedModel: "vision-model"
    )
    let configuration = LocalAPIProviderConfiguration(
      providerName: provider.name,
      upstreamModel: "vision-model",
      apiKey: "test-secret",
      chatCompletionsURL: URL(string: "https://example.com/v1/chat/completions")!
    )
    let resolved = TomoResolvedModel(
      identifier: "test-provider/vision-model",
      provider: provider,
      model: "vision-model",
      configuration: configuration
    )
    let prompt = TomoPromptInput(
      text: "",
      attachments: [
        TomoAttachmentInput(
          name: "broken.png",
          mediaType: "image/png",
          data: Data([0x89, 0x50, 0x4E, 0x47])
        ),
      ]
    )

    XCTAssertThrowsError(try TomoInferenceService.makeRequest(
      prompt: prompt,
      resolvedModel: resolved,
      systemPrompt: ""
    ))
  }

  func testEveryCommandFamilyParses() throws {
    let cases: [([String], TomoCommand)] = [
      (["providers"], .providersList),
      (["providers", "select", "openai"], .providerSelect),
      (["models"], .modelsList),
      (["models", "select", "openai/gpt-4o-mini"], .modelSelect),
      (["personas"], .personasList),
      (["personas", "clear"], .personaClear),
      (["chat", "status"], .chatStatus),
      (["chat", "last", "--role", "assistant"], .chatLast),
      (["chat", "search", "needle"], .chatSearch),
      (["chat", "delete", UUID().uuidString, "--force"], .chatDelete),
      (["chat", "clear", "--force"], .chatClear),
      (["config", "get", "highlight-theme"], .configGet),
      (["server", "start", "--port", "8787"], .serverStart),
      (["capture", "screen"], .capture),
      (["window", "move", "left"], .windowMove),
      (["settings", "Providers"], .settingsOpen),
      (["updates", "check"], .updatesCheck),
      (["hotkeys", "list"], .hotkeysList),
      (["history"], .historyList),
      (["history", "--source", "headless"], .historyList),
      (["history", "show"], .historyShow),
      (["history", "search", "needle"], .historySearch),
      (["history", "export", "--all"], .historyExport),
      (["history", "delete", "1a2b3c4d", "--force"], .historyDelete),
      (["about"], .aboutOpen),
      (["--version"], .version),
    ]

    for (arguments, expected) in cases {
      let invocation = try CLIArgumentParser.parse(arguments: arguments, stdinData: nil)
      guard case .request(let request) = invocation.kind else {
        return XCTFail("Expected request for \(arguments)")
      }
      XCTAssertEqual(request.command, expected, "Failed for \(arguments)")
    }
  }

  // MARK: History

  private func historyInvocation(_ arguments: [String], json: Bool = false) throws -> (TomoRequest, CLIInvocation) {
    let invocation = try CLIHistoryParser.parse(
      arguments,
      json: json,
      now: Date(timeIntervalSince1970: 1_000_000),
      currentDirectory: "/tmp/work"
    )
    guard case .request(let request) = invocation.kind else {
      throw CLIUsageError("Expected a request")
    }
    return (request, invocation)
  }

  func testHistorySearchCarriesQueryFiltersAndFlags() throws {
    let (request, _) = try historyInvocation([
      "search", "export", "\"rate limit\"", "--role", "assistant", "--source", "ui",
      "--model", "gpt", "--since", "3d", "--limit", "5", "--thinking", "--conversations",
    ])
    let query = try XCTUnwrap(request.history)

    XCTAssertEqual(request.command, .historySearch)
    XCTAssertEqual(query.text, "export \"rate limit\"")
    XCTAssertEqual(query.role, "assistant")
    XCTAssertEqual(query.source, .ui)
    XCTAssertEqual(query.model, "gpt")
    XCTAssertEqual(query.since, Date(timeIntervalSince1970: 1_000_000 - 3 * 86_400))
    XCTAssertEqual(query.limit, 5)
    XCTAssertTrue(query.includeThinking)
    XCTAssertTrue(query.groupByConversation)
  }

  func testHistoryRequestRoundTripsOverTheWire() throws {
    let (request, _) = try historyInvocation(["export", "--query", "needle", "--since", "2w"])
    let data = try JSONEncoder.tomoCompanion.encode(request)
    let decoded = try JSONDecoder.tomoCompanion.decode(TomoRequest.self, from: data)

    XCTAssertEqual(decoded.history, request.history)
    XCTAssertEqual(decoded.command, .historyExport)
  }

  func testHistoryExportParsesDestinationsAndFormats() throws {
    let (fileRequest, fileInvocation) = try historyInvocation([
      "export", "1a2b3c4d", "-f", "markdown", "-o", "notes/chat.md", "--force",
    ])
    let fileOptions = try XCTUnwrap(fileInvocation.historyExport)
    XCTAssertEqual(fileRequest.history?.identifiers, ["1a2b3c4d"])
    XCTAssertEqual(fileOptions.format, .md)
    XCTAssertEqual(fileOptions.destination, .file(URL(fileURLWithPath: "/tmp/work/notes/chat.md")))
    XCTAssertTrue(fileOptions.force)
    XCTAssertTrue(fileOptions.expectsSingleConversation)

    let (_, splitInvocation) = try historyInvocation([
      "export", "--since", "2026-12-01", "-f", "openai", "--split", "/tmp/out",
    ])
    let splitOptions = try XCTUnwrap(splitInvocation.historyExport)
    XCTAssertEqual(splitOptions.format, .openai)
    XCTAssertEqual(splitOptions.destination, .directory(URL(fileURLWithPath: "/tmp/out")))
    XCTAssertFalse(splitOptions.expectsSingleConversation)

    let (_, stdoutInvocation) = try historyInvocation(["export", "--all", "-f", "jsonl"])
    XCTAssertEqual(stdoutInvocation.historyExport?.destination, .standardOutput)
  }

  func testHistoryExportRejectsAmbiguousOrEmptySelections() {
    let invalid: [[String]] = [
      ["export"],
      ["export", "1a2b3c4d", "--all"],
      ["export", "1a2b3c4d", "--query", "x"],
      ["export", "--all", "--since", "1d"],
      ["export", "1a2b3c4d", "--source", "ui"],
      ["export", "--all", "--role", "user"],
      ["export", "--all", "-o", "a.md", "--split", "dir"],
      ["export", "--all", "-f", "pdf"],
      ["list", "--format", "md"],
      ["search"],
      ["search", "x", "--role", "robot"],
      ["show", "a", "b"],
      ["delete"],
      ["list", "--since", "yesterday"],
      ["list", "--limit", "0"],
    ]
    for arguments in invalid {
      XCTAssertThrowsError(try historyInvocation(arguments), "\(arguments)") { error in
        XCTAssertTrue(error is CLIUsageError, "\(arguments): \(error)")
      }
    }
    XCTAssertThrowsError(try historyInvocation(["export", "--all"], json: true))
    XCTAssertNoThrow(try historyInvocation(["export", "--all", "-o", "a.json"], json: true))
  }

  func testHistoryDatesAcceptDaysTimesAndSpans() throws {
    let now = Date(timeIntervalSince1970: 1_000_000)
    XCTAssertEqual(try CLIHistoryParser.date("90m", now: now, isUpperBound: false), now.addingTimeInterval(-5_400))
    XCTAssertEqual(try CLIHistoryParser.date("2w", now: now, isUpperBound: false), now.addingTimeInterval(-1_209_600))
    XCTAssertEqual(
      try CLIHistoryParser.date("2026-12-09T10:00:00Z", now: now, isUpperBound: false),
      Date(timeIntervalSince1970: 1_796_810_400)
    )

    let start = try CLIHistoryParser.date("2026-12-09", now: now, isUpperBound: false)
    let end = try CLIHistoryParser.date("2026-12-09", now: now, isUpperBound: true)
    XCTAssertEqual(Calendar.current.component(.hour, from: start), 0)
    XCTAssertTrue(Calendar.current.isDate(start, inSameDayAs: end))
    XCTAssertGreaterThan(end.timeIntervalSince(start), 86_399)
  }

  func testNoHistoryFlagReachesHeadlessPromptsOnly() throws {
    let invocation = try CLIArgumentParser.parse(arguments: ["hello", "--no-history"], stdinData: nil)
    guard case .request(let request) = invocation.kind else { return XCTFail("Expected a request") }
    XCTAssertEqual(request.prompt?.saveHistory, false)

    let defaultInvocation = try CLIArgumentParser.parse(arguments: ["hello"], stdinData: nil)
    guard case .request(let defaultRequest) = defaultInvocation.kind else { return XCTFail("Expected a request") }
    XCTAssertNil(defaultRequest.prompt?.saveHistory)

    XCTAssertThrowsError(try CLIArgumentParser.parse(arguments: ["ui", "hi", "--no-history"], stdinData: nil))
  }

  func testHistoryDeleteRequiresForceAtTheApp() throws {
    let (request, _) = try historyInvocation(["delete", "1a2b3c4d", "9f8e7d6c"])
    XCTAssertEqual(request.history?.identifiers, ["1a2b3c4d", "9f8e7d6c"])
    XCTAssertFalse(request.force)
  }

  func testNotFoundErrorsUseTheirOwnCode() {
    XCTAssertEqual(CompanionError.notFound("x").code, "not_found")
  }

  func testDestructiveCommandsPreserveForceFlag() throws {
    let invocation = try CLIArgumentParser.parse(
      arguments: ["models", "remove", "gpt-4o", "--provider", "OpenAI", "--force"],
      stdinData: nil
    )
    guard case .request(let request) = invocation.kind else {
      return XCTFail("Expected a request")
    }

    XCTAssertEqual(request.command, .modelRemove)
    XCTAssertTrue(request.force)
    XCTAssertEqual(request.model, TomoModelInput(provider: "OpenAI", model: "gpt-4o"))
  }
}
