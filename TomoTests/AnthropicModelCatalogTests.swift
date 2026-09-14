import Foundation
import Testing
@testable import Tomo

struct AnthropicModelCatalogTests {
    private let baseURL = "https://api.anthropic.com/v1"
    private let model = "claude-fixture-future"

    @Test func capabilityParsingDistinguishesMissingFromUnsupported() throws {
        let page = try AnthropicModelReasoning.parsePage(Data(#"""
        {"data":[
          {"id":"future","capabilities":{"effort":{"supported":true,"low":{"supported":true},"high":{"supported":false},"ultra":{"supported":true}},"thinking":{"types":{"adaptive":{"supported":true}}}}},
          {"id":"disabled","capabilities":{"effort":{"supported":false,"low":{"supported":true}},"thinking":{"supported":false}}},
          {"id":"no-levels","capabilities":{"effort":{"supported":true}}},
          {"id":"unknown","capabilities":null}
        ],"has_more":false,"last_id":"unknown"}
        """#.utf8))
        let ultra = try #require(ReasoningEffort(rawValue: "ultra"))
        #expect(page.models["future"]?.efforts == [.low, ultra])
        #expect(page.models["future"]?.adaptiveThinking == true)
        #expect(page.models["disabled"]?.efforts == [])
        #expect(page.models["disabled"]?.adaptiveThinking == false)
        #expect(page.models["no-levels"]?.efforts == nil)
        #expect(page.models["unknown"]?.efforts == nil)
        #expect(page.models["unknown"]?.adaptiveThinking == nil)
        #expect(page.next == nil)
        for invalid in [#"{"data":[{}],"has_more":false}"#, #"{"data":[],"has_more":true}"#, #"{"data":[]}"#] {
            #expect(throws: (any Error).self) { try AnthropicModelReasoning.parsePage(Data(invalid.utf8)) }
        }
    }

    @Test func paginatesCoalescesAndCachesWithoutPersistingCredentials() async throws {
        let suite = "TomoAnthropicCatalogTests." + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let fixture = fixture()
        let catalog = AnthropicModelCatalog(session: fixture.session, userDefaults: defaults)
        async let first: Void = catalog.refreshIfNeeded(apiKey: "fixture-secret")
        async let second: Void = catalog.refreshIfNeeded(apiKey: "fixture-secret")
        _ = await (first, second)
        await catalog.refreshIfNeeded(apiKey: "fixture-secret")
        #expect(CatalogFixtureProtocol.count(fixture.id) == 2)
        #expect(catalog.model(model)?.efforts?.map(\.rawValue) == ["high", "ultra"])
        #expect(catalog.model("claude-fixture-output-only")?.adaptiveThinking == false)
        let data = try #require(defaults.data(forKey: "tomo.anthropic.reasoningCatalog.v1"))
        #expect(String(data: data, encoding: .utf8)?.contains("fixture-secret") == false)
        let offline = AnthropicModelCatalog(session: fixture.session, userDefaults: defaults)
        #expect(offline.model(model) == catalog.model(model))
        await offline.refreshIfNeeded(apiKey: "fixture-secret")
        #expect(CatalogFixtureProtocol.count(fixture.id) == 2)
    }

    @Test func missingAndRejectedKeysAllowFallbackAndCorrectedKeysRetry() async {
        let fixture = fixture()
        let catalog = AnthropicModelCatalog(session: fixture.session)
        await catalog.refreshIfNeeded(apiKey: nil)
        await catalog.refreshIfNeeded(apiKey: "")
        #expect(CatalogFixtureProtocol.count(fixture.id) == 0)
        await catalog.refreshIfNeeded(apiKey: "rejected", model: "claude-fixture-alias")
        await catalog.refreshIfNeeded(apiKey: "rejected", model: "claude-fixture-alias")
        #expect(CatalogFixtureProtocol.count(fixture.id) == 1)
        #expect(ModelEffortSupport.levels(baseURL: baseURL, model: "claude-opus-4-8", anthropicCatalog: catalog).contains(.xhigh))
        await catalog.refreshIfNeeded(apiKey: "fixture-secret")
        #expect(CatalogFixtureProtocol.count(fixture.id) == 3)
        #expect(catalog.model(model) != nil)
    }

    @Test func aliasesResolveThroughTheModelAPIAndAreCached() async {
        let fixture = fixture()
        let catalog = AnthropicModelCatalog(session: fixture.session)
        await catalog.refreshIfNeeded(apiKey: "fixture-secret", model: "claude-fixture-alias")
        #expect(catalog.model("claude-fixture-alias")?.efforts?.map(\.rawValue) == ["ultra"])
        #expect(CatalogFixtureProtocol.count(fixture.id) == 3)
        await catalog.refreshIfNeeded(apiKey: "fixture-secret", model: "claude-fixture-alias")
        #expect(CatalogFixtureProtocol.count(fixture.id) == 3)
    }

    @Test func savedSelectionsSurviveLoadingUntilCapabilitiesAreKnown() async throws {
        let catalog = AnthropicModelCatalog(session: fixture().session)
        let effort = try #require(ReasoningEffort(rawValue: "ultra"))
        var provider = Provider(name: "Anthropic", baseURL: baseURL)
        provider.setEffort(effort, for: model)
        provider.setEffort(.high, for: "claude-fixture-no-effort")
        #expect(provider.effort(for: model, anthropicCatalog: catalog) == effort)
        await catalog.refreshIfNeeded(apiKey: "fixture-secret")
        #expect(provider.effort(for: model, anthropicCatalog: catalog) == effort)
        #expect(provider.effort(for: "claude-fixture-no-effort", anthropicCatalog: catalog) == nil)
    }

    @Test(arguments: ["second-page-error", "repeated-cursor", "malformed"])
    func failedRefreshKeepsTheWholePreviousSnapshot(scenario: String) async throws {
        let suite = "TomoAnthropicCatalogTests." + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let catalog = AnthropicModelCatalog(session: fixture().session, userDefaults: defaults)
        await catalog.refreshIfNeeded(apiKey: "fixture-secret")
        let key = "tomo.anthropic.reasoningCatalog.v1"
        let data = try #require(defaults.data(forKey: key))
        var snapshot = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        snapshot["fetchedAt"] = Date.distantPast.timeIntervalSinceReferenceDate
        defaults.set(try JSONSerialization.data(withJSONObject: snapshot), forKey: key)
        let bad = fixture(scenario)
        let restored = AnthropicModelCatalog(session: bad.session, userDefaults: defaults)
        await restored.refreshIfNeeded(apiKey: "fixture-secret")
        #expect(restored.model(model) == catalog.model(model))
        #expect(restored.model("claude-fixture-output-only") == catalog.model("claude-fixture-output-only"))
        #expect(CatalogFixtureProtocol.count(bad.id) <= 2)
    }

    @Test func discoveryOverridesTheFallbackWithoutGuessingModelDefaults() async throws {
        let catalog = AnthropicModelCatalog(session: fixture().session)
        await catalog.refreshIfNeeded(apiKey: "fixture-secret")
        #expect(ModelEffortSupport.levels(baseURL: baseURL, model: model, anthropicCatalog: catalog).map(\.rawValue) == ["high", "ultra"])
        #expect(ModelEffortSupport.levels(baseURL: baseURL, model: "claude-fixture-no-effort", anthropicCatalog: catalog).isEmpty)
        #expect(ModelEffortSupport.levels(baseURL: baseURL, model: "claude-opus-4-8", anthropicCatalog: catalog).contains(.xhigh))
        #expect(ModelEffortSupport.levels(baseURL: "https://custom.invalid/v1", model: model, anthropicCatalog: catalog).isEmpty)
        #expect(!ModelEffortSupport.anthropicThinksByDefault(baseURL: baseURL, model: model))
        #expect(ModelEffortSupport.anthropicSupportsAdaptiveThinking(model: model, catalog: catalog))
        #expect(!ModelEffortSupport.anthropicSupportsAdaptiveThinking(model: "claude-fixture-output-only", catalog: catalog))
        for name in [model, "claude-fixture-output-only"] {
            let request = try AnthropicEffortAdapter.makeRequest(body: [
                "model": name, "messages": [["role": "user", "content": "Hello"]],
            ], chatCompletionsURL: URL(string: baseURL + "/chat/completions")!, apiKey: "fixture-secret",
                effort: .high, includeThinking: true, catalog: catalog)
            let body = try #require(JSONSerialization.jsonObject(with: requireBody(request)) as? [String: Any])
            #expect((body["output_config"] as? [String: String])?["effort"] == "high")
            #expect((body["thinking"] != nil) == (name == model))
        }
    }

    @Test(arguments: [false, true])
    func headlessRequestsDiscoverBeforeValidatingSavedEffort(stream: Bool) async throws {
        let fixture = fixture()
        let catalog = AnthropicModelCatalog(session: fixture.session)
        var provider = Provider(name: "Anthropic", baseURL: baseURL, models: [model], selectedModel: model)
        let effort = try #require(ReasoningEffort(rawValue: "ultra"))
        provider.setEffort(effort, for: model)
        let resolved = TomoResolvedModel(identifier: "anthropic/\(model)", provider: provider, model: model,
            configuration: .init(providerName: provider.name, upstreamModel: model, apiKey: "fixture-secret",
                chatCompletionsURL: URL(string: baseURL + "/chat/completions")!))
        let service = TomoInferenceService(session: fixture.session, anthropicCatalog: catalog)
        var frames: [TomoResponse] = []
        for try await frame in service.responses(requestID: UUID(),
            prompt: .init(text: "Hello", stream: stream, includeThinking: true), resolvedModel: resolved,
            systemPrompt: "", personaName: nil) { frames.append(frame) }
        #expect(frames.last?.success == true)
        #expect(frames.last?.inference?.text == "Answer")
        #expect(frames.last?.inference?.thinking == "Summary")
        #expect(CatalogFixtureProtocol.count(fixture.id) == 3)
        if stream { #expect(frames.compactMap(\.thinkingChunk).joined() == "Summary") }
        else { #expect(frames.count == 1) }
    }

    private func requireBody(_ request: URLRequest) throws -> Data { try #require(request.httpBody) }

    private func fixture(_ scenario: String = "success") -> (session: URLSession, id: String) {
        let id = UUID().uuidString
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [CatalogFixtureProtocol.self]
        configuration.httpAdditionalHeaders = ["X-Fixture-ID": id, "X-Fixture-Scenario": scenario]
        return (URLSession(configuration: configuration), id)
    }
}

private final class CatalogFixtureProtocol: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    private static var counts: [String: Int] = [:]
    static func count(_ id: String) -> Int { lock.withLock { counts[id] ?? 0 } }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let id = request.value(forHTTPHeaderField: "X-Fixture-ID") ?? ""
        Self.lock.withLock { Self.counts[id, default: 0] += 1 }
        let scenario = request.value(forHTTPHeaderField: "X-Fixture-Scenario") ?? "success"
        let laterPage = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems?.contains { $0.name == "after_id" } == true
        var status = 200
        var contentType = "application/json"
        let body: Data
        if request.value(forHTTPHeaderField: "x-api-key") != "fixture-secret"
            || request.value(forHTTPHeaderField: "anthropic-version") != "2023-06-01" {
            status = 401
            body = Data(#"{"error":{"message":"Invalid fixture credentials"}}"#.utf8)
        } else if request.url!.path.hasPrefix("/v1/models/") {
            body = Data(#"{"id":"claude-fixture-resolved","capabilities":{"effort":{"ultra":{"supported":true}},"thinking":{"types":{"adaptive":{"supported":true}}}}}"#.utf8)
        } else if request.url!.path == "/v1/messages" {
            let object = (try? JSONSerialization.jsonObject(with: requestData())) as? [String: Any] ?? [:]
            let effort = (object["output_config"] as? [String: String])?["effort"]
            if effort != "ultra" || (object["thinking"] as? [String: String])?["type"] != "adaptive" {
                status = 400
                body = Data(#"{"error":{"message":"Missing discovered request settings"}}"#.utf8)
            } else if object["stream"] as? Bool == true {
                contentType = "text/event-stream"
                body = Data("""
                data: {"type":"content_block_delta","delta":{"type":"thinking_delta","thinking":"Summary"}}

                data: {"type":"content_block_delta","delta":{"type":"text_delta","text":"Answer"}}

                data: {"type":"message_stop"}


                """.utf8)
            } else {
                body = Data(#"{"type":"message","content":[{"type":"thinking","thinking":"Summary"},{"type":"text","text":"Answer"}]}"#.utf8)
            }
        } else if scenario == "malformed" {
            body = Data(#"{"data":[{}],"has_more":false}"#.utf8)
        } else if laterPage && scenario == "second-page-error" {
            status = 503
            body = Data(#"{"error":{"message":"Unavailable"}}"#.utf8)
        } else if !laterPage || scenario == "repeated-cursor" {
            body = Data(#"{"data":[{"id":"claude-fixture-future","capabilities":{"effort":{"supported":true,"high":{"supported":true},"ultra":{"supported":true}},"thinking":{"types":{"adaptive":{"supported":true}}}}}],"has_more":true,"last_id":"claude-fixture-future"}"#.utf8)
        } else {
            body = Data(#"{"data":[{"id":"claude-fixture-output-only","capabilities":{"effort":{"high":{"supported":true}},"thinking":{"types":{"adaptive":{"supported":false}}}}},{"id":"claude-fixture-no-effort","capabilities":{"effort":{"supported":false}}},{"id":"claude-opus-4-8","capabilities":null}],"has_more":false}"#.utf8)
        }
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: status,
            httpVersion: "HTTP/1.1", headerFields: ["Content-Type": contentType])!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    private func requestData() -> Data {
        if let data = request.httpBody { return data }
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var bytes = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let count = stream.read(&bytes, maxLength: bytes.count)
            guard count > 0 else { break }
            data.append(contentsOf: bytes.prefix(count))
        }
        return data
    }
}
