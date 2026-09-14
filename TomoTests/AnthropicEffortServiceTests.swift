import Foundation
import Testing
@testable import Tomo

struct AnthropicEffortServiceTests {
    @Test func streamsThinkingSeparatelyFromAnswerThroughTheURLSessionTransport() async throws {
        let service = makeService()
        var answer = ""
        var thinking = ""
        for try await chunk in service.stream(request("success")) {
            answer += chunk.choices?.first?.delta?.content ?? ""
            thinking += chunk.choices?.first?.delta?.reasoningContent ?? ""
        }
        #expect(answer == "Hello 🌍")
        #expect(thinking == "Summary")
    }

    @Test(arguments: ["truncated", "http-error", "stream-error"])
    func incompleteAndFailedStreamsThrow(scenario: String) async {
        do {
            for try await _ in makeService().stream(request(scenario)) {}
            Issue.record("Expected a provider error for \(scenario)")
        } catch {
            #expect(!error.localizedDescription.isEmpty)
        }
    }

    @Test func nonStreamingResponseUsesTheSameAnswerFormat() async throws {
        let response = try await makeService().chat(request("completion"))
        #expect(response.choices?.first?.message?.content == "Hello")
    }

    private func makeService() -> AnthropicEffortService {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [EffortFixtureProtocol.self]
        return AnthropicEffortService(session: URLSession(configuration: configuration))
    }

    private func request(_ scenario: String) -> URLRequest {
        URLRequest(url: URL(string: "https://effort-tests.invalid/\(scenario)")!)
    }
}

private final class EffortFixtureProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let scenario = request.url!.lastPathComponent
        let status = scenario == "http-error" ? 429 : 200
        let completion = scenario == "completion" || scenario == "http-error"
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: [
            "Content-Type": completion ? "application/json" : "text/event-stream",
        ])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        let body: String
        switch scenario {
        case "http-error": body = #"{"error":{"message":"Rate limited"}}"#
        case "completion": body = #"{"type":"message","content":[{"type":"text","text":"Hello"}],"usage":{"input_tokens":1,"output_tokens":2}}"#
        case "stream-error": body = "data: {\"type\":\"error\",\"error\":{\"message\":\"Overloaded\"}}\n\n"
        default:
            body = """
            event: message_start
            data: {"type":"message_start","message":{"usage":{"input_tokens":5}}}

            event: content_block_delta
            data: {"type":"content_block_delta","delta":{"type":"thinking_delta","thinking":"Summary"}}

            event: content_block_delta
            data: {"type":"content_block_delta","delta":{"type":"text_delta","text":"Hello 🌍"}}


            """ + (scenario == "truncated" ? "" : "data: {\"type\":\"message_stop\"}\n\n")
        }
        // Feed arbitrary byte boundaries, including within a multibyte character.
        for byte in body.utf8 {
            client?.urlProtocol(self, didLoad: Data([byte]))
        }
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
