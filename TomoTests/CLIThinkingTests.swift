import Foundation
import Testing
@testable import Tomo

struct CLIThinkingTests {
    @Test(arguments: [["ui", "--thinking", "Hello"], ["--ui", "--thinking", "Hello"]])
    func launchingTheUIKeepsBothStreamsOutOfTheTerminal(arguments: [String]) throws {
        let invocation = try CLIArgumentParser.parse(arguments: arguments, stdinData: nil)
        guard case let .request(request) = invocation.kind else { Issue.record("Expected UI submission"); return }
        #expect(request.command == .submitToUI)
        #expect(request.prompt?.mode == .ui)
        #expect(!invocation.streamsPlainText)
        #expect(!invocation.showsThinking)

        let stdout = Pipe()
        let stderr = Pipe()
        var output = CLIStreamOutput(streamAnswer: invocation.streamsPlainText, showThinking: invocation.showsThinking,
            standardOutput: stdout.fileHandleForWriting, standardError: stderr.fileHandleForWriting)
        output.receive(TomoResponse(id: request.id, success: true, outputChunk: "Answer", thinkingChunk: "Summary", isFinal: false))
        output.finish()
        try stdout.fileHandleForWriting.close()
        try stderr.fileHandleForWriting.close()
        #expect(stdout.fileHandleForReading.readDataToEndOfFile().isEmpty)
        #expect(stderr.fileHandleForReading.readDataToEndOfFile().isEmpty)
    }

    @Test func flagSupportsStreamingBufferedAndJSONOutput() throws {
        for flags in [[], ["--no-stream"], ["--json"]] {
            let invocation = try CLIArgumentParser.parse(arguments: ["--thinking", "Hello"] + flags, stdinData: nil)
            guard case let .request(request) = invocation.kind else { Issue.record("Expected a prompt"); return }
            #expect(request.prompt?.includeThinking == true)
            #expect(request.prompt?.stream == !flags.contains("--no-stream"))
            #expect(invocation.showsThinking == !flags.contains("--json"))
            #expect(invocation.streamsPlainText == flags.isEmpty)
        }
        let ordinary = try CLIArgumentParser.parse(arguments: ["Hello"], stdinData: nil)
        #expect(!ordinary.showsThinking)
        guard case let .request(request) = ordinary.kind else { return }
        #expect(request.prompt?.includeThinking != true)
    }

    @Test func protocolRemainsCompatibleWithEarlierBuilds() throws {
        let old = Data(#"{"mode":"headless","text":"Hello","attachments":[],"noPersona":false,"stream":true,"newChat":false,"options":{}}"#.utf8)
        #expect(try JSONDecoder().decode(TomoPromptInput.self, from: old).includeThinking == nil)
        let frame = TomoResponse(id: UUID(), success: true, thinkingChunk: "Plan", isFinal: false)
        let decoded = try JSONDecoder.tomoCompanion.decode(TomoResponse.self, from: JSONEncoder.tomoCompanion.encode(frame))
        #expect(decoded.thinkingChunk == "Plan")
        #expect(decoded.outputChunk == nil)
        #expect(!decoded.isFinal)
        let oldFrame = TomoResponse(id: UUID(), success: true, outputChunk: "Answer")
        let oldDecoded = try JSONDecoder.tomoCompanion.decode(TomoResponse.self, from: JSONEncoder.tomoCompanion.encode(oldFrame))
        #expect(oldDecoded.thinkingChunk == nil)
    }

    @Test(arguments: [true, false]) func outputKeepsThinkingOnStderrAndDoesNotRepeatFinalText(stream: Bool) throws {
        let stdout = Pipe()
        let stderr = Pipe()
        var output = CLIStreamOutput(streamAnswer: stream, showThinking: true, standardOutput: stdout.fileHandleForWriting, standardError: stderr.fileHandleForWriting)
        let id = UUID()
        if stream {
            output.receive(TomoResponse(id: id, success: true, thinkingChunk: "Plan ", isFinal: false))
            output.receive(TomoResponse(id: id, success: true, thinkingChunk: "🌍", isFinal: false))
            output.receive(TomoResponse(id: id, success: true, outputChunk: "Hello 🌍", isFinal: false))
        }
        output.receive(TomoResponse(id: id, success: true, inference: .init(text: "Hello 🌍", model: "test", provider: "Test", persona: nil, durationMilliseconds: 1, inputTokens: nil, outputTokens: nil, thinking: "Plan 🌍")))
        output.finish()
        try stdout.fileHandleForWriting.close()
        try stderr.fileHandleForWriting.close()
        #expect(String(data: stdout.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) == (stream ? "Hello 🌍\n" : ""))
        #expect(String(data: stderr.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) == "Thinking:\nPlan 🌍\n\n")
        #expect(output.printedAnswer == stream)
    }

    @Test func ordinaryAndJSONOutputDoNotPrintThinkingToStderr() throws {
        let stdout = Pipe()
        let stderr = Pipe()
        var output = CLIStreamOutput(streamAnswer: false, showThinking: false, standardOutput: stdout.fileHandleForWriting, standardError: stderr.fileHandleForWriting)
        output.receive(TomoResponse(id: UUID(), success: true, thinkingChunk: "Ignored", isFinal: false))
        output.finish()
        try stdout.fileHandleForWriting.close()
        try stderr.fileHandleForWriting.close()
        #expect(stdout.fileHandleForReading.readDataToEndOfFile().isEmpty)
        #expect(stderr.fileHandleForReading.readDataToEndOfFile().isEmpty)
    }

    @Test(arguments: ["openai", "google", "anthropic", "compatible"], [true, false])
    func inferenceReturnsSeparateThinkingAndAnswerWithUsage(provider: String, stream: Bool) async throws {
        let frames = try await responses(provider: provider, stream: stream)
        let final = try #require(frames.last)
        #expect(final.success)
        #expect(final.isFinal)
        #expect(final.inference?.text == "Hello 🌍")
        #expect(final.inference?.thinking == "Plan 🌍")
        #expect(final.inference?.inputTokens == 3)
        #expect(final.inference?.outputTokens == 7)
        if stream {
            #expect(frames.compactMap(\.thinkingChunk).joined() == "Plan 🌍")
            #expect(frames.compactMap(\.outputChunk).joined() == "Hello 🌍")
        } else {
            #expect(frames.count == 1)
        }
    }

    @Test(arguments: ["openai", "google", "anthropic", "compatible"])
    func ordinaryInferenceStillReturnsOnlyAnswer(provider: String) async throws {
        let frames = try await responses(provider: provider, includeThinking: false)
        #expect(frames.last?.success == true)
        #expect(frames.last?.inference?.thinking == nil)
        #expect(frames.compactMap(\.thinkingChunk).isEmpty)
        #expect(frames.last?.inference?.text == "Hello 🌍")
    }

    @Test(arguments: ["http-error", "stream-error", "truncated", "fallback", "no-thinking"])
    func handlesMissingSummariesAndStreamFailures(scenario: String) async throws {
        let frames = try await responses(provider: "openai", scenario: scenario)
        let final = try #require(frames.last)
        if ["fallback", "no-thinking"].contains(scenario) {
            #expect(final.success)
            #expect(final.inference?.text == "Hello 🌍")
            #expect(final.inference?.thinking == nil)
        } else {
            #expect(!final.success)
            #expect(final.message?.isEmpty == false)
        }
    }

    @Test func sharedAdaptersPreserveSupportedCLIOptionsAndRejectUnmappedOnes() throws {
        for provider in ["openai", "google", "anthropic"] {
            let model = try resolved(provider)
            let prompt = TomoPromptInput(text: "Hello", includeThinking: true, options: ["max_tokens": "1234", "reasoning_effort": "low"])
            let request = try TomoInferenceService.makeRequest(prompt: prompt, resolvedModel: model, systemPrompt: "System")
            let data = try requireBody(request)
            let body = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
            switch provider {
            case "openai":
                #expect(request.url?.path == "/v1/responses")
                #expect(body["max_output_tokens"] as? Int == 1234)
                #expect(body["reasoning"] as? [String: String] == ["effort": "low", "summary": "auto"])
            case "google":
                let generation = body["generationConfig"] as? [String: Any]
                #expect(generation?["maxOutputTokens"] as? Int == 1234)
                #expect((generation?["thinkingConfig"] as? [String: Any])?["thinkingLevel"] as? String == "low")
            default:
                #expect(body["max_tokens"] as? Int == 1234)
                #expect((body["thinking"] as? [String: String])?["display"] == "summarized")
            }
            #expect(throws: (any Error).self) {
                try TomoInferenceService.makeRequest(prompt: .init(text: "Hello", includeThinking: true, options: ["unknown_option": "true"]), resolvedModel: model, systemPrompt: "")
            }
        }
    }

    private func requireBody(_ request: URLRequest) throws -> Data {
        try #require(request.httpBody)
    }

    private func responses(provider: String, stream: Bool = true, includeThinking: Bool = true, scenario: String = "success") async throws -> [TomoResponse] {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [CLIThinkingFixtureProtocol.self]
        configuration.httpAdditionalHeaders = ["X-Tomo-Test-Scenario": scenario]
        let service = TomoInferenceService(session: URLSession(configuration: configuration))
        var frames: [TomoResponse] = []
        let model = try resolved(provider)
        for try await frame in service.responses(requestID: UUID(), prompt: .init(text: "Hello", stream: stream, includeThinking: includeThinking), resolvedModel: model, systemPrompt: "", personaName: nil) {
            frames.append(frame)
        }
        return frames
    }

    private func resolved(_ name: String) throws -> TomoResolvedModel {
        let (baseURL, model): (String, String)
        switch name {
        case "openai": (baseURL, model) = ("https://api.openai.com/v1", "gpt-6-astra")
        case "google": (baseURL, model) = ("https://generativelanguage.googleapis.com/v1beta/openai/", "gemini-3.8-flash")
        case "anthropic": (baseURL, model) = ("https://api.anthropic.com/v1", "claude-opus-5")
        default: (baseURL, model) = ("https://compatible.invalid/v1", "reasoner")
        }
        var provider = Provider(name: name, baseURL: baseURL, models: [model], selectedModel: model)
        provider.setEffort(.high, for: model)
        return TomoResolvedModel(identifier: "\(name)/\(model)", provider: provider, model: model, configuration: .init(providerName: name, upstreamModel: model, apiKey: "fixture", chatCompletionsURL: try LocalAPIEndpointBuilder.chatCompletionsURL(baseURL: baseURL)))
    }
}

private final class CLIThinkingFixtureProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let scenario = request.value(forHTTPHeaderField: "X-Tomo-Test-Scenario") ?? "success"
        let nativeOpenAI = request.url!.path.hasSuffix("/responses")
        let nativeGoogle = request.url!.path.contains(":streamGenerateContent")
        let nativeAnthropic = request.url!.path.hasSuffix("/messages")
        let requestBody = (try? JSONSerialization.jsonObject(with: requestData())) as? [String: Any] ?? [:]
        let stream = nativeGoogle || requestBody["stream"] as? Bool == true
        let fallback = scenario == "fallback" && (requestBody["reasoning"] as? [String: Any])?["summary"] != nil
        let status = scenario == "http-error" ? 429 : (fallback ? 403 : 200)
        var events: [[String: Any]] = []
        var object: [String: Any]?
        if status != 200 {
            object = ["error": ["message": fallback ? "Reasoning summaries require verification" : "Rate limited"]]
        } else if nativeOpenAI {
            if scenario == "stream-error" {
                events = [["type": "response.failed", "response": ["error": ["message": "Failed"]]]]
            } else {
                if !["fallback", "no-thinking"].contains(scenario) { events.append(["type": "response.reasoning_summary_text.delta", "delta": "Plan 🌍"]) }
                events.append(["type": "response.output_text.delta", "delta": "Hello 🌍"])
                if scenario != "truncated" { events.append(["type": "response.completed", "response": ["usage": ["input_tokens": 3, "output_tokens": 7]]]) }
            }
        } else if nativeGoogle {
            events = [["candidates": [["content": ["parts": [["thought": true, "text": "Plan 🌍"], ["text": "Hello 🌍"]]], "finishReason": "STOP"]], "usageMetadata": ["promptTokenCount": 3, "candidatesTokenCount": 2, "thoughtsTokenCount": 5]]]
        } else if nativeAnthropic {
            if stream {
                events = [
                    ["type": "message_start", "message": ["usage": ["input_tokens": 3]]],
                    ["type": "content_block_delta", "delta": ["type": "thinking_delta", "thinking": "Plan 🌍"]],
                    ["type": "content_block_delta", "delta": ["type": "text_delta", "text": "Hello 🌍"]],
                    ["type": "message_delta", "usage": ["output_tokens": 7]], ["type": "message_stop"],
                ]
            } else {
                object = ["type": "message", "content": [["type": "thinking", "thinking": "Plan 🌍"], ["type": "text", "text": "Hello 🌍"]], "usage": ["input_tokens": 3, "output_tokens": 7]]
            }
        } else if stream {
            events = [
                ["choices": [["delta": ["reasoning_content": "Plan 🌍"]]]],
                ["choices": [["delta": ["content": "Hello 🌍"]]], "usage": ["prompt_tokens": 3, "completion_tokens": 7]],
            ]
        } else {
            object = ["choices": [["message": ["reasoning_content": "Plan 🌍", "content": "Hello 🌍"]]], "usage": ["prompt_tokens": 3, "completion_tokens": 7]]
        }
        let body: Data
        if let object { body = try! JSONSerialization.data(withJSONObject: object) }
        else {
            var lines = events.map { "data: " + String(data: try! JSONSerialization.data(withJSONObject: $0), encoding: .utf8)! + "\n\n" }.joined()
            if !nativeOpenAI && !nativeGoogle && !nativeAnthropic { lines += "data: [DONE]\n\n" }
            body = Data(lines.utf8)
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": object == nil ? "text/event-stream" : "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        for byte in body { client?.urlProtocol(self, didLoad: Data([byte])) }
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    private func requestData() -> Data {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            guard count > 0 else { break }
            data.append(contentsOf: buffer.prefix(count))
        }
        return data
    }
}
