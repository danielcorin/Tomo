import Foundation
import Network

struct LocalHTTPRequest: Sendable {
    let method: String
    let path: String
    let headers: [String: String]
    let body: Data
}

struct LocalHTTPResponse: Sendable {
    enum Body: Sendable {
        case data(Data)
        case stream(AsyncThrowingStream<Data, Error>)
    }

    let statusCode: Int
    let headers: [String: String]
    let body: Body

    static func json(statusCode: Int, object: Any) -> LocalHTTPResponse {
        let data = (try? JSONSerialization.data(withJSONObject: object)) ?? Data("{}".utf8)
        return LocalHTTPResponse(
            statusCode: statusCode,
            headers: ["Content-Type": "application/json"],
            body: .data(data)
        )
    }

    static func openAIError(
        statusCode: Int,
        message: String,
        type: String = "invalid_request_error",
        parameter: String? = nil,
        code: String? = nil
    ) -> LocalHTTPResponse {
        var error: [String: Any] = [
            "message": message,
            "type": type,
        ]
        error["param"] = parameter ?? NSNull()
        error["code"] = code ?? NSNull()
        return .json(statusCode: statusCode, object: ["error": error])
    }
}

enum LocalHTTPRequestParseResult {
    case incomplete
    case request(LocalHTTPRequest)
    case failure(statusCode: Int, message: String)
}

enum LocalHTTPRequestParser {
    private static let headerDelimiter = Data("\r\n\r\n".utf8)
    private static let lineDelimiter = Data("\r\n".utf8)
    private static let maximumHeaderSize = 64 * 1024
    private static let maximumBodySize = 32 * 1024 * 1024
    static let maximumWireSize = 34 * 1024 * 1024

    static func parse(_ data: Data) -> LocalHTTPRequestParseResult {
        guard data.count <= maximumWireSize else {
            return .failure(statusCode: 413, message: "Request is too large.")
        }
        guard let headerRange = data.range(of: headerDelimiter) else {
            if data.count > maximumHeaderSize {
                return .failure(statusCode: 431, message: "Request headers are too large.")
            }
            return .incomplete
        }
        guard data.distance(from: data.startIndex, to: headerRange.lowerBound) <= maximumHeaderSize else {
            return .failure(statusCode: 431, message: "Request headers are too large.")
        }

        let headerData = data[..<headerRange.lowerBound]
        guard let headerString = String(data: headerData, encoding: .isoLatin1) else {
            return .failure(statusCode: 400, message: "Request headers are invalid.")
        }

        let lines = headerString.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else {
            return .failure(statusCode: 400, message: "Request line is missing.")
        }

        let requestParts = requestLine.split(separator: " ", omittingEmptySubsequences: true)
        guard requestParts.count == 3,
              requestParts[2].hasPrefix("HTTP/")
        else {
            return .failure(statusCode: 400, message: "Request line is invalid.")
        }

        var headers: [String: String] = [:]
        for line in lines.dropFirst() where !line.isEmpty {
            guard let separator = line.firstIndex(of: ":") else {
                return .failure(statusCode: 400, message: "Request header is invalid.")
            }
            let name = line[..<separator]
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
            let valueStart = line.index(after: separator)
            let value = line[valueStart...]
                .trimmingCharacters(in: .whitespacesAndNewlines)
            headers[name] = value
        }

        let bodyStart = headerRange.upperBound
        let availableBody = Data(data[bodyStart...])
        let body: Data

        if headers["transfer-encoding"]?.lowercased().contains("chunked") == true {
            switch parseChunkedBody(availableBody) {
            case .incomplete:
                return .incomplete
            case let .failure(statusCode, message):
                return .failure(statusCode: statusCode, message: message)
            case let .request(chunkedRequest):
                body = chunkedRequest.body
            }
        } else if let contentLengthValue = headers["content-length"] {
            guard let contentLength = Int(contentLengthValue), contentLength >= 0 else {
                return .failure(statusCode: 400, message: "Content-Length is invalid.")
            }
            guard contentLength <= maximumBodySize else {
                return .failure(statusCode: 413, message: "Request body is too large.")
            }
            guard availableBody.count >= contentLength else {
                return .incomplete
            }
            body = Data(availableBody.prefix(contentLength))
        } else {
            let method = requestParts[0].uppercased()
            guard method == "GET" || method == "HEAD" || method == "OPTIONS" else {
                return .failure(statusCode: 411, message: "Content-Length is required.")
            }
            body = Data()
        }

        return .request(LocalHTTPRequest(
            method: requestParts[0].uppercased(),
            path: String(requestParts[1]),
            headers: headers,
            body: body
        ))
    }

    private static func parseChunkedBody(_ data: Data) -> LocalHTTPRequestParseResult {
        var cursor = data.startIndex
        var decoded = Data()

        while true {
            guard let sizeLineRange = data.range(of: lineDelimiter, in: cursor ..< data.endIndex) else {
                return .incomplete
            }

            guard let sizeLine = String(data: data[cursor ..< sizeLineRange.lowerBound], encoding: .ascii),
                  let sizeText = sizeLine.split(separator: ";", maxSplits: 1).first,
                  let chunkSize = Int(sizeText.trimmingCharacters(in: .whitespaces), radix: 16),
                  chunkSize >= 0
            else {
                return .failure(statusCode: 400, message: "Chunked request body is invalid.")
            }

            cursor = sizeLineRange.upperBound

            if chunkSize == 0 {
                while true {
                    guard let trailerRange = data.range(of: lineDelimiter, in: cursor ..< data.endIndex) else {
                        return .incomplete
                    }
                    if trailerRange.lowerBound == cursor {
                        return .request(LocalHTTPRequest(
                            method: "",
                            path: "",
                            headers: [:],
                            body: decoded
                        ))
                    }
                    cursor = trailerRange.upperBound
                }
            }

            guard decoded.count + chunkSize <= maximumBodySize else {
                return .failure(statusCode: 413, message: "Request body is too large.")
            }

            guard data.distance(from: cursor, to: data.endIndex) >= chunkSize + lineDelimiter.count else {
                return .incomplete
            }

            let chunkEnd = data.index(cursor, offsetBy: chunkSize)
            decoded.append(data[cursor ..< chunkEnd])
            let delimiterEnd = data.index(chunkEnd, offsetBy: lineDelimiter.count)
            guard Data(data[chunkEnd ..< delimiterEnd]) == lineDelimiter else {
                return .failure(statusCode: 400, message: "Chunked request body is invalid.")
            }
            cursor = delimiterEnd
        }
    }
}

final class LocalHTTPServer {
    typealias Handler = @Sendable (LocalHTTPRequest) async -> LocalHTTPResponse

    private var listeners: [NWListener]
    private let queue = DispatchQueue(label: "llc.wvlen.Tomo.LocalHTTPServer")
    private let queueKey = DispatchSpecificKey<Void>()
    private let handler: Handler
    private let usesDynamicPort: Bool
    private var connections: [UUID: LocalHTTPConnection] = [:]
    private var readyListeners: Set<ObjectIdentifier> = []
    private var didReportReady = false
    private var didReportFailure = false
    private var stateHandler: ((Result<Void, Error>) -> Void)?
    private var cancellingListeners: [ObjectIdentifier: NWListener] = [:]
    private var stopCompletions: [() -> Void] = []
    private var isStopping = false
    private var isStopped = false

    var boundPort: UInt16? {
        listeners.first?.port?.rawValue
    }

    init(port: UInt16, handler: @escaping Handler) throws {
        guard let networkPort = NWEndpoint.Port(rawValue: port) else {
            throw LocalAPIConfigurationError.invalidModelIdentifier
        }

        usesDynamicPort = port == 0
        let hosts: [NWEndpoint.Host] = usesDynamicPort
            ? [.ipv4(.loopback)]
            : [.ipv4(.loopback), .ipv6(.loopback)]
        listeners = try hosts.map {
            try Self.makeListener(host: $0, port: networkPort)
        }
        self.handler = handler
        queue.setSpecific(key: queueKey, value: ())
    }

    func start(stateHandler: @escaping (Result<Void, Error>) -> Void) {
        self.stateHandler = stateHandler
        for listener in listeners {
            start(listener)
        }
    }

    func stop(completion: (() -> Void)? = nil) {
        if DispatchQueue.getSpecific(key: queueKey) != nil {
            stopOnQueue(completion: completion)
        } else {
            queue.sync {
                stopOnQueue(completion: completion)
            }
        }
    }

    private func stopOnQueue(completion: (() -> Void)?) {
        if let completion {
            stopCompletions.append(completion)
        }

        if isStopped {
            finishStopping()
            return
        }

        guard !isStopping else { return }
        isStopping = true
        stateHandler = nil

        let listenersToCancel = listeners
        listeners.removeAll()
        listenersToCancel.forEach { listener in
            let id = ObjectIdentifier(listener)
            cancellingListeners[id] = listener
            listener.newConnectionHandler = nil
            listener.stateUpdateHandler = { [weak self] state in
                guard case .cancelled = state else { return }
                self?.listenerDidCancel(id)
            }
            listener.cancel()
        }

        let connectionsToCancel = Array(connections.values)
        connections.removeAll()
        connectionsToCancel.forEach { $0.cancel() }

        readyListeners.removeAll()

        if cancellingListeners.isEmpty {
            finishStopping()
        }
    }

    private func listenerDidCancel(_ id: ObjectIdentifier) {
        cancellingListeners[id]?.stateUpdateHandler = nil
        cancellingListeners[id] = nil

        if cancellingListeners.isEmpty {
            finishStopping()
        }
    }

    private func finishStopping() {
        isStopping = false
        isStopped = true

        let completions = stopCompletions
        stopCompletions.removeAll()
        completions.forEach { $0() }
    }

    private func accept(_ connection: NWConnection) {
        let id = UUID()
        let client = LocalHTTPConnection(
            connection: connection,
            queue: queue,
            handler: handler
        ) { [weak self] in
            self?.connections[id] = nil
        }
        connections[id] = client
        client.start()
    }

    private func start(_ listener: NWListener) {
        listener.stateUpdateHandler = { [weak self, weak listener] state in
            guard let self, let listener else { return }
            self.handle(state, for: listener)
        }

        listener.newConnectionHandler = { [weak self] connection in
            self?.accept(connection)
        }
        listener.start(queue: queue)
    }

    private func handle(_ state: NWListener.State, for listener: NWListener) {
        switch state {
        case .ready:
            readyListeners.insert(ObjectIdentifier(listener))

            if usesDynamicPort, listeners.count == 1,
               let assignedPort = listener.port
            {
                do {
                    let ipv6Listener = try Self.makeListener(
                        host: .ipv6(.loopback),
                        port: assignedPort
                    )
                    listeners.append(ipv6Listener)
                    start(ipv6Listener)
                    return
                } catch {
                    reportFailure(error)
                    return
                }
            }

            if readyListeners.count == listeners.count, !didReportReady {
                didReportReady = true
                stateHandler?(.success(()))
            }

        case let .failed(error):
            reportFailure(error)
        default:
            break
        }
    }

    private func reportFailure(_ error: Error) {
        guard !didReportFailure else { return }
        didReportFailure = true
        stateHandler?(.failure(error))
    }

    private static func makeListener(
        host: NWEndpoint.Host,
        port: NWEndpoint.Port
    ) throws -> NWListener {
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        parameters.requiredLocalEndpoint = .hostPort(host: host, port: port)
        return try NWListener(using: parameters)
    }
}

private final class LocalHTTPConnection {
    private let connection: NWConnection
    private let queue: DispatchQueue
    private let handler: LocalHTTPServer.Handler
    private let completion: () -> Void
    private var requestBuffer = Data()
    private var responseTask: Task<Void, Never>?
    private var isFinished = false

    init(
        connection: NWConnection,
        queue: DispatchQueue,
        handler: @escaping LocalHTTPServer.Handler,
        completion: @escaping () -> Void
    ) {
        self.connection = connection
        self.queue = queue
        self.handler = handler
        self.completion = completion
    }

    func start() {
        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .failed, .cancelled:
                self?.responseTask?.cancel()
                self?.finish()
            default:
                break
            }
        }
        connection.start(queue: queue)
        receiveMoreData()
    }

    func cancel() {
        responseTask?.cancel()
        connection.cancel()
        finish()
    }

    private func receiveMoreData() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, isComplete, error in
            guard let self, !isFinished else { return }

            if let data {
                requestBuffer.append(data)
            }

            if requestBuffer.count > LocalHTTPRequestParser.maximumWireSize {
                processFailure(statusCode: 413, message: "Request is too large.")
                return
            }

            switch LocalHTTPRequestParser.parse(requestBuffer) {
            case let .request(request):
                process(request)
            case let .failure(statusCode, message):
                processFailure(statusCode: statusCode, message: message)
            case .incomplete:
                if error != nil || isComplete {
                    processFailure(statusCode: 400, message: "Request ended before it was complete.")
                } else {
                    receiveMoreData()
                }
            }
        }
    }

    private func process(_ request: LocalHTTPRequest) {
        responseTask = Task { [weak self] in
            guard let self else { return }
            let response = await handler(request)
            do {
                try await send(response)
            } catch {
                // The client may have disconnected while an upstream request was active.
            }
            finish()
        }
    }

    private func processFailure(statusCode: Int, message: String) {
        responseTask = Task { [weak self] in
            guard let self else { return }
            let response = LocalHTTPResponse.openAIError(
                statusCode: statusCode,
                message: message
            )
            try? await send(response)
            finish()
        }
    }

    private func send(_ response: LocalHTTPResponse) async throws {
        switch response.body {
        case let .data(body):
            let header = responseHeader(
                statusCode: response.statusCode,
                headers: response.headers,
                contentLength: body.count
            )
            var payload = header
            payload.append(body)
            try await sendContent(payload, isComplete: true)

        case let .stream(stream):
            let header = responseHeader(
                statusCode: response.statusCode,
                headers: response.headers,
                contentLength: nil
            )
            try await sendContent(header, isComplete: false)
            for try await chunk in stream where !chunk.isEmpty {
                try Task.checkCancellation()
                try await sendContent(chunk, isComplete: false)
            }
            try await sendContent(nil, isComplete: true)
        }
    }

    private func sendContent(_ data: Data?, isComplete: Bool) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            connection.send(
                content: data,
                contentContext: isComplete ? .finalMessage : .defaultMessage,
                isComplete: isComplete,
                completion: .contentProcessed { error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else {
                        continuation.resume()
                    }
                }
            )
        }
    }

    private func responseHeader(
        statusCode: Int,
        headers: [String: String],
        contentLength: Int?
    ) -> Data {
        var lines = ["HTTP/1.1 \(statusCode) \(Self.reasonPhrase(for: statusCode))"]
        var responseHeaders = headers.filter { name, value in
            !name.contains("\r") && !name.contains("\n") &&
                !value.contains("\r") && !value.contains("\n") &&
                name.lowercased() != "content-length" &&
                name.lowercased() != "transfer-encoding" &&
                name.lowercased() != "connection"
        }
        responseHeaders["Connection"] = "close"
        responseHeaders["Cache-Control"] = responseHeaders["Cache-Control"] ?? "no-store"
        if let contentLength {
            responseHeaders["Content-Length"] = String(contentLength)
        }
        for (name, value) in responseHeaders.sorted(by: { $0.key < $1.key }) {
            lines.append("\(name): \(value)")
        }
        lines.append("")
        lines.append("")
        return Data(lines.joined(separator: "\r\n").utf8)
    }

    private func finish() {
        queue.async { [weak self] in
            self?.finishOnQueue()
        }
    }

    private func finishOnQueue() {
        guard !isFinished else { return }
        isFinished = true
        connection.stateUpdateHandler = nil
        connection.cancel()
        completion()
    }

    private static func reasonPhrase(for statusCode: Int) -> String {
        switch statusCode {
        case 200: "OK"
        case 204: "No Content"
        case 400: "Bad Request"
        case 404: "Not Found"
        case 405: "Method Not Allowed"
        case 411: "Length Required"
        case 413: "Payload Too Large"
        case 415: "Unsupported Media Type"
        case 431: "Request Header Fields Too Large"
        case 500: "Internal Server Error"
        case 502: "Bad Gateway"
        case 503: "Service Unavailable"
        default: "HTTP Response"
        }
    }
}
