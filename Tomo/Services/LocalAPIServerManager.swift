import Foundation
import OSLog

@MainActor
final class LocalAPIServerManager: ObservableObject {
    enum Status: Equatable {
        case stopped
        case starting(Int)
        case running(Int)
        case failed(String)
    }

    static let shared = LocalAPIServerManager()

    @Published private(set) var isEnabled: Bool
    @Published private(set) var port: Int
    @Published private(set) var status: Status = .stopped

    private let userDefaults: UserDefaults
    private let proxy: LocalAPIUpstreamProxy
    private let logger = Logger(subsystem: AppConfig.loggingSubsystem, category: "LocalAPIServer")
    private var server: LocalHTTPServer?
    private var isStopping = false
    private var pendingStartPort: Int?

    private init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
        isEnabled = userDefaults.bool(forKey: AppConfig.localAPIEnabledKey)

        let savedPort = userDefaults.integer(forKey: AppConfig.localAPIPortKey)
        port = Self.isValidPort(savedPort) ? savedPort : AppConfig.defaultLocalAPIPort
        proxy = LocalAPIUpstreamProxy()
    }

    func startIfEnabled() {
        guard isEnabled else { return }
        start(port: port)
    }

    func configure(enabled: Bool, port newPort: Int) {
        guard Self.isValidPort(newPort) else {
            status = .failed("Port must be between 1024 and 65535.")
            return
        }

        isEnabled = enabled
        port = newPort
        userDefaults.set(enabled, forKey: AppConfig.localAPIEnabledKey)
        userDefaults.set(newPort, forKey: AppConfig.localAPIPortKey)

        if enabled {
            start(port: newPort)
        } else {
            stop()
        }
    }

    func stop() {
        pendingStartPort = nil
        status = .stopped

        guard let server else { return }
        beginStopping(server)
    }

    static func isValidPort(_ port: Int) -> Bool {
        (1024 ... 65_535).contains(port)
    }

    private func start(port: Int) {
        if server != nil {
            switch status {
            case let .starting(activePort), let .running(activePort):
                if activePort == port, !isStopping {
                    return
                }
            case .stopped, .failed:
                break
            }
        }

        if isStopping {
            pendingStartPort = port
            status = .starting(port)
            return
        }

        if let server {
            pendingStartPort = port
            status = .starting(port)
            beginStopping(server)
            return
        }

        startNewServer(port: port)
    }

    private func startNewServer(port: Int) {
        pendingStartPort = nil
        status = .starting(port)

        do {
            let server = try LocalHTTPServer(port: UInt16(port)) { [proxy] request in
                await proxy.handle(request)
            }
            self.server = server
            server.start { [weak self, weak server] result in
                Task { @MainActor in
                    guard let self, let server, self.server === server else { return }
                    switch result {
                    case .success:
                        self.status = .running(port)
                        self.logger.info("Local Chat Completions API listening on 127.0.0.1:\(port)")
                    case let .failure(error):
                        self.pendingStartPort = nil
                        self.status = .failed(error.localizedDescription)
                        self.logger.error("Local Chat Completions API failed: \(error.localizedDescription)")
                        self.beginStopping(server)
                    }
                }
            }
        } catch {
            status = .failed(error.localizedDescription)
            logger.error("Unable to start local Chat Completions API: \(error.localizedDescription)")
        }
    }

    private func beginStopping(_ server: LocalHTTPServer) {
        guard !isStopping else { return }
        isStopping = true

        server.stop { [weak self, weak server] in
            Task { @MainActor in
                guard let self, let server, self.server === server else { return }
                self.server = nil
                self.isStopping = false

                if let port = self.pendingStartPort, self.isEnabled {
                    self.pendingStartPort = nil
                    self.startNewServer(port: port)
                } else if !self.isEnabled {
                    self.status = .stopped
                }
            }
        }
    }
}

private final class LocalAPIUpstreamProxy: @unchecked Sendable {
    private let session: URLSession

    init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 600
        configuration.timeoutIntervalForResource = 3_600
        configuration.httpAdditionalHeaders = ["Accept-Encoding": "identity"]
        session = URLSession(configuration: configuration)
    }

    func handle(_ request: LocalHTTPRequest) async -> LocalHTTPResponse {
        let path = request.path.split(separator: "?", maxSplits: 1).first.map(String.init) ?? request.path

        if request.method == "GET", path == "/v1/models" || path == "/models" {
            return await modelsResponse()
        }

        guard path == "/v1/chat/completions" || path == "/chat/completions" else {
            return .openAIError(
                statusCode: 404,
                message: "Route not found. Use POST /v1/chat/completions."
            )
        }

        guard request.method == "POST" else {
            return .openAIError(
                statusCode: 405,
                message: "The chat completions endpoint only accepts POST requests."
            )
        }

        guard request.headers["content-type"]?
            .lowercased()
            .hasPrefix("application/json") == true
        else {
            return .openAIError(
                statusCode: 415,
                message: "Content-Type must be application/json."
            )
        }

        do {
            let requestedModel = try LocalAPIChatRequestBody.modelIdentifier(in: request.body)
            let providerConfiguration = try await MainActor.run {
                try ProviderConfigurationManager.shared.localAPIConfiguration(
                    for: requestedModel
                )
            }
            let upstreamBody = try LocalAPIChatRequestBody.replacingModel(
                in: request.body,
                with: providerConfiguration.upstreamModel
            )
            return try await proxy(
                request: request,
                body: upstreamBody,
                provider: providerConfiguration
            )
        } catch let error as LocalAPIRequestValidationError {
            let parameter: String?
            switch error {
            case .missingModel:
                parameter = "model"
            case .missingMessages:
                parameter = "messages"
            case .invalidJSON:
                parameter = nil
            }
            return .openAIError(
                statusCode: 400,
                message: error.localizedDescription,
                parameter: parameter
            )
        } catch let error as LocalAPIConfigurationError {
            return configurationErrorResponse(error)
        } catch {
            return .openAIError(
                statusCode: 502,
                message: "Failed to reach the configured provider: \(error.localizedDescription)",
                type: "api_connection_error"
            )
        }
    }

    private func modelsResponse() async -> LocalHTTPResponse {
        let identifiers = await MainActor.run {
            ProviderConfigurationManager.shared.localAPIModelIdentifiers()
        }
        let models: [[String: Any]] = identifiers.map { identifier in
            let provider = (try? LocalAPIModelIdentifier.parse(identifier))?.provider ?? "Tomo"
            return [
                "id": identifier,
                "object": "model",
                "created": 0,
                "owned_by": provider,
            ]
        }
        return .json(statusCode: 200, object: [
            "object": "list",
            "data": models,
        ])
    }

    private func proxy(
        request: LocalHTTPRequest,
        body: Data,
        provider: LocalAPIProviderConfiguration
    ) async throws -> LocalHTTPResponse {
        var upstreamRequest = URLRequest(url: provider.chatCompletionsURL)
        upstreamRequest.httpMethod = "POST"
        upstreamRequest.httpBody = body
        upstreamRequest.timeoutInterval = 600
        upstreamRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        upstreamRequest.setValue("Bearer \(provider.apiKey)", forHTTPHeaderField: "Authorization")
        upstreamRequest.setValue(request.headers["accept"] ?? "application/json", forHTTPHeaderField: "Accept")
        upstreamRequest.setValue("identity", forHTTPHeaderField: "Accept-Encoding")

        let forwardedHeaders = [
            "openai-organization": "OpenAI-Organization",
            "openai-project": "OpenAI-Project",
            "http-referer": "HTTP-Referer",
            "x-title": "X-Title",
        ]
        for (incomingName, upstreamName) in forwardedHeaders {
            if let value = request.headers[incomingName] {
                upstreamRequest.setValue(value, forHTTPHeaderField: upstreamName)
            }
        }

        let (bytes, response) = try await session.bytes(for: upstreamRequest)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }

        let excludedResponseHeaders = Set([
            "connection",
            "content-encoding",
            "content-length",
            "keep-alive",
            "proxy-authenticate",
            "proxy-authorization",
            "te",
            "trailer",
            "transfer-encoding",
            "upgrade",
        ])
        var headers: [String: String] = [:]
        for (key, value) in httpResponse.allHeaderFields {
            guard let name = key as? String else { continue }
            if !excludedResponseHeaders.contains(name.lowercased()) {
                headers[name] = String(describing: value)
            }
        }
        headers["X-Tomo-Provider"] = provider.providerName

        let stream = AsyncThrowingStream<Data, Error> { continuation in
            let task = Task {
                do {
                    var chunk = Data()
                    chunk.reserveCapacity(8 * 1024)
                    for try await byte in bytes {
                        try Task.checkCancellation()
                        chunk.append(byte)
                        if byte == 0x0A || chunk.count >= 8 * 1024 {
                            continuation.yield(chunk)
                            chunk.removeAll(keepingCapacity: true)
                        }
                    }
                    if !chunk.isEmpty {
                        continuation.yield(chunk)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }

        return LocalHTTPResponse(
            statusCode: httpResponse.statusCode,
            headers: headers,
            body: .stream(stream)
        )
    }

    private func configurationErrorResponse(_ error: LocalAPIConfigurationError) -> LocalHTTPResponse {
        switch error {
        case .invalidModelIdentifier:
            return .openAIError(
                statusCode: 400,
                message: error.localizedDescription,
                parameter: "model"
            )
        case .providerNotFound, .modelNotConfigured:
            return .openAIError(
                statusCode: 404,
                message: error.localizedDescription,
                parameter: "model",
                code: "model_not_found"
            )
        case .missingAPIKey:
            return .openAIError(
                statusCode: 503,
                message: error.localizedDescription,
                type: "server_error"
            )
        case .invalidBaseURL:
            return .openAIError(
                statusCode: 503,
                message: error.localizedDescription,
                type: "server_error"
            )
        }
    }
}
