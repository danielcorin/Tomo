import Foundation
import Testing
@testable import Tomo

struct LocalHTTPRequestParserTests {
    @Test func parsesChatCompletionsRequestWithoutAuthorization() throws {
        let body = Data(#"{"model":"openai/gpt-4o-mini","messages":[]}"#.utf8)
        let header = "POST /v1/chat/completions HTTP/1.1\r\n" +
            "Host: localhost\r\n" +
            "Content-Type: application/json\r\n" +
            "Content-Length: \(body.count)\r\n\r\n"
        var data = Data(header.utf8)
        data.append(body)

        guard case let .request(request) = LocalHTTPRequestParser.parse(data) else {
            Issue.record("Expected a complete HTTP request")
            return
        }

        #expect(request.method == "POST")
        #expect(request.path == "/v1/chat/completions")
        #expect(request.headers["authorization"] == nil)
        #expect(request.body == body)
    }

    @Test func waitsForCompleteRequestBody() {
        let data = Data("POST /v1/chat/completions HTTP/1.1\r\nContent-Length: 10\r\n\r\n{}".utf8)

        guard case .incomplete = LocalHTTPRequestParser.parse(data) else {
            Issue.record("Expected an incomplete request")
            return
        }
    }

    @Test func parsesChunkedJSONRequestBody() {
        let request =
            "POST /v1/chat/completions HTTP/1.1\r\n" +
            "Transfer-Encoding: chunked\r\n\r\n" +
            "7\r\n{\"model\r\n" +
            "4\r\n\":1}\r\n" +
            "0\r\n\r\n"
        let data = Data(request.utf8)

        guard case let .request(request) = LocalHTTPRequestParser.parse(data) else {
            Issue.record("Expected a complete chunked request")
            return
        }

        #expect(String(data: request.body, encoding: .utf8) == #"{"model":1}"#)
    }

    @Test func rejectsPostWithoutBodyLength() {
        let data = Data("POST /v1/chat/completions HTTP/1.1\r\nHost: localhost\r\n\r\n".utf8)

        guard case let .failure(statusCode, _) = LocalHTTPRequestParser.parse(data) else {
            Issue.record("Expected the request to be rejected")
            return
        }

        #expect(statusCode == 411)
    }

    @Test func rejectsHeadersThatExceedTheLimitEvenWhenComplete() {
        let data = Data((
            "GET /v1/models HTTP/1.1\r\nX-Fill: " +
            String(repeating: "a", count: 65 * 1024) +
            "\r\n\r\n"
        ).utf8)

        guard case let .failure(statusCode, _) = LocalHTTPRequestParser.parse(data) else {
            Issue.record("Expected oversized headers to be rejected")
            return
        }
        #expect(statusCode == 431)
    }

    @Test func rejectsRequestsThatExceedTheWireLimit() {
        let data = Data(repeating: 0, count: LocalHTTPRequestParser.maximumWireSize + 1)

        guard case let .failure(statusCode, _) = LocalHTTPRequestParser.parse(data) else {
            Issue.record("Expected an oversized request to be rejected")
            return
        }
        #expect(statusCode == 413)
    }

    @Test func serverAcceptsLoopbackHTTPRequests() async throws {
        let server = try LocalHTTPServer(port: 0) { request in
            LocalHTTPResponse.json(statusCode: 200, object: [
                "method": request.method,
                "path": request.path,
            ])
        }
        defer { server.stop() }

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            server.start { result in
                continuation.resume(with: result)
            }
        }

        let port = try #require(server.boundPort)
        for host in ["127.0.0.1", "[::1]"] {
            let url = try #require(URL(string: "http://\(host):\(port)/v1/models"))
            let (data, response) = try await URLSession.shared.data(from: url)
            let httpResponse = try #require(response as? HTTPURLResponse)
            let object = try #require(
                JSONSerialization.jsonObject(with: data) as? [String: String]
            )

            #expect(httpResponse.statusCode == 200)
            #expect(object["method"] == "GET")
            #expect(object["path"] == "/v1/models")
        }
    }

    @Test func stoppedServerImmediatelyReleasesItsPort() async throws {
        var firstServer: LocalHTTPServer? = try LocalHTTPServer(port: 0) { _ in
            .json(statusCode: 200, object: [:])
        }
        try await start(firstServer)
        let port = try #require(firstServer?.boundPort)

        await stop(firstServer)
        firstServer = nil

        let restartedServer = try LocalHTTPServer(port: port) { _ in
            .json(statusCode: 200, object: [:])
        }
        defer { restartedServer.stop() }

        try await start(restartedServer)
        #expect(restartedServer.boundPort == port)
    }

    private func start(_ server: LocalHTTPServer?) async throws {
        let server = try #require(server)
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            server.start { result in
                continuation.resume(with: result)
            }
        }
    }

    private func stop(_ server: LocalHTTPServer?) async {
        guard let server else { return }
        await withCheckedContinuation { continuation in
            server.stop {
                continuation.resume()
            }
        }
    }
}
