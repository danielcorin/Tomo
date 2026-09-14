import Foundation
import SwiftOpenAI
import Testing
@testable import Tomo

struct OpenRouterReasoningTests {
    private let baseURL = "https://openrouter.ai/api/v1"
    private let model = "fixture/reasoner"

    @Test func discoveryDistinguishesMissingNullAndMandatoryEfforts() throws {
        let models = try OpenRouterModelReasoning.parseModels(Data(#"""
        {"data":[
          {"id":"fixture/reasoner","reasoning":{"supported_efforts":["future","xhigh","high","low","none"],"mandatory":true}},
          {"id":"fixture/all","reasoning":{"supported_efforts":null}},
          {"id":"fixture/budget-only","reasoning":{"supports_max_tokens":true}},
          {"id":"fixture/plain"}, {"id":"openrouter/auto"}
        ]}
        """#.utf8))
        let future = try #require(ReasoningEffort(rawValue: "future"))
        #expect(models[model]?.efforts == [.low, .high, .xhigh, future])
        #expect(models[model]?.mandatory == true)
        #expect(models["fixture/all"]?.efforts == ReasoningEffort.standardLevels)
        #expect(models["fixture/budget-only"]?.efforts == [])
        #expect(models["fixture/plain"]?.efforts == [])
        #expect(models["openrouter/auto"]?.efforts == [])
        #expect(models[model + ":free"] == nil)
        #expect(models["reasoner"] == nil)
        for invalid in [#"{"data":[]}"#, #"{"data":[{}]}"#, #"{"error":"unavailable"}"#] {
            #expect(throws: (any Error).self) { try OpenRouterModelReasoning.parseModels(Data(invalid.utf8)) }
        }
    }

    @Test func publicMetadataIsCachedAndFailedRefreshRetainsSavedCapabilities() async throws {
        let suite = "TomoOpenRouterTests." + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let catalog = OpenRouterModelCatalog(session: session(), userDefaults: defaults)
        await catalog.refreshIfNeeded()
        #expect(catalog.model(model)?.efforts == [.low, .high, .xhigh])
        let key = "tomo.openRouter.reasoningCatalog.v1"
        let cached = try #require(defaults.data(forKey: key))
        var object = try #require(JSONSerialization.jsonObject(with: cached) as? [String: Any])
        object["fetchedAt"] = Date.distantPast.timeIntervalSinceReferenceDate
        defaults.set(try JSONSerialization.data(withJSONObject: object), forKey: key)
        let offline = OpenRouterModelCatalog(session: session("catalog-error"), userDefaults: defaults)
        await offline.refreshIfNeeded()
        #expect(offline.model(model)?.efforts == [.low, .high, .xhigh])
        #expect(offline.model("unknown") == nil)
        let empty = OpenRouterModelCatalog(session: session("catalog-error"))
        await empty.refreshIfNeeded()
        let request = try OpenRouterReasoningAdapter.makeRequest(body: ["model": model], baseURL: baseURL,
            apiKey: "fixture", includeThinking: true, catalog: empty)
        #expect((try json(request)["reasoning"] as? [String: Any])?["effort"] == nil)
    }

    @Test(arguments: [true, false])
    func effortMappingPreservesOptionsAndSeparatesThinkingVisibility(includeThinking: Bool) async throws {
        let catalog = OpenRouterModelCatalog(session: session())
        await catalog.refreshIfNeeded()
        let messages: [[String: Any]] = [
            ["role": "system", "content": "System"],
            ["role": "assistant", "content": "Previous answer"],
            ["role": "user", "content": [["type": "image_url", "image_url": ["url": "data:image/png;base64,aGVsbG8="]]]],
        ]
        let request = try OpenRouterReasoningAdapter.makeRequest(body: [
            "model": model, "messages": messages, "stream": true, "reasoning_effort": "xhigh",
            "max_tokens": 4096, "provider": ["order": ["test"]], "temperature": 0.5,
        ], baseURL: baseURL, apiKey: "fixture", includeThinking: includeThinking, catalog: catalog)
        let body = try json(request)
        let reasoning = try #require(body["reasoning"] as? [String: Any])
        #expect(request.url?.absoluteString == baseURL + "/chat/completions")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer fixture")
        #expect(reasoning["effort"] as? String == "xhigh")
        #expect(reasoning["exclude"] as? Bool == !includeThinking)
        #expect(reasoning["enabled"] == nil)
        #expect(body["reasoning_effort"] == nil)
        #expect(body["max_tokens"] as? Int == 4096)
        #expect(body["temperature"] as? Double == 0.5)
        #expect(body["provider"] as? [String: [String]] == ["order": ["test"]])
        #expect(NSDictionary(dictionary: ["messages": messages]).isEqual(to: ["messages": body["messages"]!]))
    }

    @Test func cliOverridesSavedEffortWithoutLosingDisplayOptions() async throws {
        let catalog = OpenRouterModelCatalog(session: session())
        await catalog.refreshIfNeeded()
        let resolved = try resolvedModel(effort: .xhigh)
        for (options, expected): ([String: String], String?) in [
            ([:], "xhigh"), (["reasoning_effort": "low"], "low"),
            (["reasoning_effort": "default"], nil), (["reasoning_effort": "null"], nil),
            (["reasoning": #"{"effort":"high"}"#], "high"),
            (["reasoning": #"{"max_tokens":2048}"#], nil),
            (["reasoning": #"{"exclude":true}"#], "xhigh"),
            (["include_reasoning": "false"], "xhigh"),
        ] {
            let request = try TomoInferenceService.makeRequest(
                prompt: .init(text: "Hello", includeThinking: true, options: options),
                resolvedModel: resolved, systemPrompt: "", openRouterCatalog: catalog)
            let body = try json(request)
            let reasoning = try #require(body["reasoning"] as? [String: Any])
            #expect(reasoning["effort"] as? String == expected)
            #expect(body["include_reasoning"] == nil)
            if options["include_reasoning"] == "false" || options["reasoning"]?.contains("exclude") == true {
                #expect(reasoning["exclude"] as? Bool == true)
            }
            if options["reasoning"]?.contains("max_tokens") == true {
                #expect(reasoning["max_tokens"] as? Int == 2048)
            }
        }
    }

    @Test func invalidAndConflictingEffortSettingsFailBeforeInference() async throws {
        let catalog = OpenRouterModelCatalog(session: session())
        await catalog.refreshIfNeeded()
        for settings: [String: Any] in [
            ["reasoning_effort": "none"], ["reasoning_effort": "max"], ["reasoning_effort": "ultra"],
            ["reasoning": ["enabled": false]], ["reasoning": ["effort": "high", "max_tokens": 2048]],
            ["reasoning_effort": "high", "reasoning": ["effort": "low"]], ["reasoning": "high"],
        ] {
            var body = settings
            body["model"] = model
            #expect(throws: (any Error).self) {
                try OpenRouterReasoningAdapter.makeRequest(body: body, baseURL: baseURL,
                    apiKey: "fixture", includeThinking: true, catalog: catalog)
            }
        }
        #expect(!OpenRouterReasoningAdapter.isOpenRouter(baseURL: "https://openrouter.ai.example/api/v1"))
    }

    @Test func uiRequestsThinkingWithoutChangingDefaultEffort() throws {
        let summary = try #require(try ThinkingSummaryRequest.make(
            parameters: .init(messages: [.init(role: .user, content: .text("Hello"))], model: .custom(model)),
            baseURL: baseURL, apiKey: "fixture"))
        #expect(summary.format == .chatCompletions)
        let body = try json(summary.request)
        #expect(body["stream"] as? Bool == true)
        #expect(body["reasoning"] as? [String: Bool] == ["exclude": false])
    }

    @Test(arguments: ["scalar", "alias", "parts", "details", "summaries", "both", "encrypted", "no-thinking", "json-fallback", "finish-only", "multiline"], [true, false])
    func inferenceStreamsAndBuffersVisibleThinkingWithAnswerAndUsage(scenario: String, stream: Bool) async throws {
        for endpoint in [baseURL, "https://custom.invalid/proxy/v1"] {
            let session = session(scenario)
            let service = TomoInferenceService(session: session, openRouterCatalog: OpenRouterModelCatalog(session: session))
            var frames: [TomoResponse] = []
            for try await frame in service.responses(requestID: UUID(),
                prompt: .init(text: "Hello", stream: stream, includeThinking: true),
                resolvedModel: try resolvedModel(baseURL: endpoint), systemPrompt: "", personaName: nil) { frames.append(frame) }
            let final = try #require(frames.last)
            let thinking: String? = ["encrypted", "no-thinking"].contains(scenario) ? nil : "Plan 🌍"
            #expect(final.success)
            #expect(final.inference?.text == "Hello 🌍")
            #expect(final.inference?.thinking == thinking)
            #expect(final.inference?.inputTokens == 3)
            #expect(final.inference?.outputTokens == 7)
            if stream {
                #expect(frames.compactMap(\.thinkingChunk).joined() == (thinking ?? ""))
                #expect(frames.compactMap(\.outputChunk).joined() == "Hello 🌍")
            } else { #expect(frames.count == 1) }
        }
    }

    @Test(arguments: [true, false])
    func ordinaryCLIResponsesDoNotLeakThinking(stream: Bool) async throws {
        let session = session("details")
        let service = TomoInferenceService(session: session, openRouterCatalog: OpenRouterModelCatalog(session: session))
        for try await frame in service.responses(requestID: UUID(),
            prompt: .init(text: "Hello", stream: stream, includeThinking: false),
            resolvedModel: try resolvedModel(), systemPrompt: "", personaName: nil) {
            #expect(frame.success)
            #expect(frame.thinkingChunk == nil)
            #expect(frame.inference?.thinking == nil)
            if frame.isFinal { #expect(frame.inference?.text == "Hello 🌍") }
        }
    }

    @Test(arguments: ["http-error", "stream-error", "truncated", "malformed"])
    func sharedUITransportSurfacesProviderAndIncompleteStreamErrors(scenario: String) async throws {
        let request = try ChatCompletionsAdapter.makeRequest(body: ["model": model, "stream": true],
            baseURL: "https://custom.invalid/proxy/v1", apiKey: "fixture")
        let summary = ThinkingSummaryRequest(format: .chatCompletions, request: request)
        do {
            for try await _ in ThinkingSummaryStreamService(session: session(scenario)).stream(summary) {}
            Issue.record("Expected an error for \(scenario)")
        } catch { #expect(!error.localizedDescription.isEmpty) }
    }

    @Test func nonStreamingAppRequestsPreserveAnswerAndDecodeStructuredThinking() async throws {
        let request = try OpenRouterReasoningAdapter.makeRequest(body: ["model": model, "stream": false],
            baseURL: baseURL, apiKey: "fixture", includeThinking: false, catalog: OpenRouterModelCatalog())
        let completion = try await ThinkingSummaryStreamService(session: session("summaries")).chatCompletions(request)
        #expect(completion.choices?.first?.message?.content == "Hello 🌍")
        #expect(completion.choices?.first?.message?.reasoningContent == "Plan 🌍")
        #expect(completion.usage?.promptTokens == 3)
        #expect(completion.usage?.completionTokens == 7)
    }

    @Test func discoveredFutureEffortNamesSurvivePersistenceAndRequestEncoding() async throws {
        let catalog = OpenRouterModelCatalog(session: session("future-effort"))
        await catalog.refreshIfNeeded()
        let effort = try #require(ReasoningEffort(rawValue: "future"))
        let restored = try JSONDecoder().decode(ReasoningEffort.self, from: JSONEncoder().encode(effort))
        #expect(restored == effort)
        #expect(restored.label == "Future")
        #expect(catalog.model(model)?.efforts.last == effort)
        let request = try TomoInferenceService.makeRequest(prompt: .init(text: "Hello", includeThinking: true),
            resolvedModel: resolvedModel(effort: restored), systemPrompt: "", openRouterCatalog: catalog)
        #expect((try json(request)["reasoning"] as? [String: Any])?["effort"] as? String == "future")
    }

    @Test func customEndpointsKeepExplicitOptionsWithoutProviderSpecificDefaults() throws {
        let resolved = try resolvedModel(baseURL: "https://custom.invalid/proxy/v1")
        let request = try TomoInferenceService.makeRequest(prompt: .init(text: "Hello", includeThinking: true,
            options: ["reasoning_effort": "provider-level", "temperature": "0.4", "extra_body": #"{"custom_setting":true}"#]),
            resolvedModel: resolved, systemPrompt: "System")
        let body = try json(request)
        #expect(request.url?.path == "/proxy/v1/chat/completions")
        #expect(body["reasoning_effort"] as? String == "provider-level")
        #expect(body["extra_body"] as? [String: Bool] == ["custom_setting": true])
        #expect(body["temperature"] as? Double == 0.4)
        #expect(body["reasoning"] == nil)
        #expect(body["thinking"] == nil)
        #expect(body["generationConfig"] == nil)
    }

    private func resolvedModel(effort: ReasoningEffort? = nil, baseURL: String? = nil) throws -> TomoResolvedModel {
        let baseURL = baseURL ?? self.baseURL
        var provider = Provider(name: "OpenRouter", baseURL: baseURL, models: [model], selectedModel: model)
        provider.setEffort(effort, for: model)
        return TomoResolvedModel(identifier: "openrouter/\(model)", provider: provider, model: model,
            configuration: .init(providerName: "OpenRouter", upstreamModel: model, apiKey: "fixture",
                chatCompletionsURL: try LocalAPIEndpointBuilder.chatCompletionsURL(baseURL: baseURL)))
    }

    private func json(_ request: URLRequest) throws -> [String: Any] {
        let data = try #require(request.httpBody)
        return try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private func session(_ scenario: String = "scalar") -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [OpenRouterFixtureProtocol.self]
        configuration.httpAdditionalHeaders = ["X-Tomo-Test-Scenario": scenario]
        return URLSession(configuration: configuration)
    }
}

private final class OpenRouterFixtureProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let scenario = request.value(forHTTPHeaderField: "X-Tomo-Test-Scenario") ?? "scalar"
        let catalog = request.url!.path.hasSuffix("/models")
        let requestBody = (try? JSONSerialization.jsonObject(with: requestData())) as? [String: Any] ?? [:]
        let stream = requestBody["stream"] as? Bool == true
        let status = (catalog && scenario == "catalog-error") || scenario == "http-error" ? 503 : 200
        var object: [String: Any]?
        var events: [[String: Any]] = []
        func container(_ text: String) -> [String: Any] {
            let details: [[String: Any]] = [
                ["type": "reasoning.summary", "summary": text],
                ["type": "reasoning.encrypted", "data": "opaque"],
            ]
            switch scenario {
            case "alias": return ["reasoning_content": text]
            case "parts": return ["reasoning_content": [["type": "text", "text": text]]]
            case "details": return ["reasoning_details": [["type": "reasoning.text", "text": text, "signature": "opaque"]]]
            case "summaries": return ["reasoning_details": details]
            case "both": return ["reasoning": text, "reasoning_content": text, "reasoning_details": details]
            case "encrypted": return ["reasoning_details": [["type": "reasoning.encrypted", "data": "opaque"]]]
            case "no-thinking": return [:]
            default: return ["reasoning": text]
            }
        }
        if status != 200 { object = ["error": ["message": "Unavailable"]] }
        else if catalog {
            // The catalog is public; inference credentials must never be sent to it.
            if request.value(forHTTPHeaderField: "Authorization") != nil {
                object = ["error": ["message": "Unexpected credentials"]]
            } else {
                let efforts = (scenario == "future-effort" ? ["future"] : []) + ["xhigh", "high", "low"]
                object = ["data": [["id": "fixture/reasoner", "reasoning": ["supported_efforts": efforts, "mandatory": true]]]]
            }
        } else if stream && scenario != "json-fallback" {
            events = ["Plan ", "🌍"].map { ["choices": [["index": 0, "delta": container($0)]]] }
            var answer: [String: Any] = ["index": 0, "delta": ["content": "Hello 🌍"]]
            if scenario != "truncated" { answer["finish_reason"] = "stop" }
            events.append(["choices": [answer]])
            events.append(["choices": [], "usage": ["prompt_tokens": 3, "completion_tokens": 7]])
            if scenario == "stream-error" { events.append(["error": ["message": "Provider disconnected"]]) }
        } else {
            var message = container("Plan 🌍")
            message["role"] = "assistant"
            message["content"] = "Hello 🌍"
            object = ["choices": [["index": 0, "message": message, "finish_reason": "stop"]], "usage": ["prompt_tokens": 3, "completion_tokens": 7]]
        }
        let body: Data
        if let object { body = try! JSONSerialization.data(withJSONObject: object) }
        else {
            let lines = events.map { event in
                let json = String(data: try! JSONSerialization.data(withJSONObject: event,
                    options: scenario == "multiline" ? [.prettyPrinted] : []), encoding: .utf8)!
                return json.components(separatedBy: "\n").map { "data: " + $0 + "\r\n" }.joined() + "\r\n"
            }.joined()
            let invalid = scenario == "malformed" ? "data: invalid-json\n\n" : ""
            body = Data((": PROCESSING\r\nevent: message\r\nid: 1\r\n\r\n" + lines + invalid
                + (["truncated", "finish-only"].contains(scenario) ? "" : "data: [DONE]\r\n\r\n")).utf8)
        }
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: status,
            httpVersion: "HTTP/1.1", headerFields: ["Content-Type": object == nil ? "text/event-stream" : "application/json"])!, cacheStoragePolicy: .notAllowed)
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
