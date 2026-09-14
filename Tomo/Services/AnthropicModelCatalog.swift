import Combine
import CryptoKit
import Foundation

struct AnthropicModelReasoning: Codable, Equatable, Sendable {
    // Missing information falls back to documented capabilities; false/[] are authoritative.
    let efforts: [ReasoningEffort]?
    let adaptiveThinking: Bool?

    static func parsePage(_ data: Data) throws -> (models: [String: Self], next: String?) {
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let models = object["data"] as? [[String: Any]],
              let hasMore = object["has_more"] as? Bool else { throw URLError(.cannotParseResponse) }
        var result: [String: Self] = [:]
        for model in models {
            guard let id = model["id"] as? String, !id.isEmpty else { throw URLError(.cannotParseResponse) }
            let capabilities = model["capabilities"] as? [String: Any] ?? [:]
            let effort = capabilities["effort"] as? [String: Any]
            var efforts: [ReasoningEffort]?
            if effort?["supported"] as? Bool == false { efforts = [] }
            else if let effort {
                let flags = effort.compactMap { key, value -> (ReasoningEffort, Bool)? in
                    guard key != "supported", let level = ReasoningEffort(rawValue: key),
                          let supported = (value as? [String: Any])?["supported"] as? Bool else { return nil }
                    return (level, supported)
                }
                if !flags.isEmpty {
                    let supported = Set(flags.filter(\.1).map(\.0))
                    let known = ReasoningEffort.standardLevels.filter { supported.contains($0) }
                    let future = supported.subtracting(ReasoningEffort.standardLevels).sorted { $0.rawValue < $1.rawValue }
                    efforts = known + future
                }
            }
            let thinking = capabilities["thinking"] as? [String: Any]
            let types = thinking?["types"] as? [String: Any]
            let adaptive = thinking?["supported"] as? Bool == false ? false
                : (types?["adaptive"] as? [String: Any])?["supported"] as? Bool
            result[id] = Self(efforts: efforts, adaptiveThinking: adaptive)
        }
        var next: String?
        if hasMore {
            guard !models.isEmpty, let last = object["last_id"] as? String, !last.isEmpty else {
                throw URLError(.cannotParseResponse)
            }
            next = last
        }
        return (result, next)
    }
}

/// Caches capabilities, not account availability. Missing models retain documented fallback.
/// Credentials are used only for fetching and are never included in the persisted snapshot.
final class AnthropicModelCatalog: ObservableObject, @unchecked Sendable {
    static let shared = AnthropicModelCatalog(userDefaults: .standard)
    let objectWillChange = ObservableObjectPublisher()
    private struct Snapshot: Codable {
        let fetchedAt: Date
        let models: [String: AnthropicModelReasoning]
    }
    private let lock = NSLock()
    private var snapshot: Snapshot?
    private var failures: [String: Date] = [:]
    private let session: URLSession
    private let userDefaults: UserDefaults?
    private let fetcher = Fetcher()
    private let cacheKey = "tomo.anthropic.reasoningCatalog.v1"

    init(session: URLSession = .shared, userDefaults: UserDefaults? = nil) {
        self.session = session
        self.userDefaults = userDefaults
        if let data = userDefaults?.data(forKey: cacheKey) {
            snapshot = try? JSONDecoder().decode(Snapshot.self, from: data)
        }
    }

    func model(_ id: String) -> AnthropicModelReasoning? {
        lock.withLock { snapshot?.models[id] }
    }

    func refreshIfNeeded(apiKey: String?, model requestedModel: String? = nil) async {
        guard let apiKey, !apiKey.isEmpty else { return }
        // A rejected key must not throttle a corrected key. Only this in-memory hash is retained.
        let identity = SHA256.hash(data: Data(apiKey.utf8)).map { String(format: "%02x", $0) }.joined()
        let now = Date()
        let needsRefresh = lock.withLock {
            if let snapshot, now.timeIntervalSince(snapshot.fetchedAt) < 86_400 { return false }
            if let failedAt = failures[identity], now.timeIntervalSince(failedAt) < 60 { return false }
            return true
        }
        if needsRefresh {
            do {
                let models = try await fetcher.fetch(session: session, apiKey: apiKey, identity: identity)
                guard !models.isEmpty else { throw URLError(.cannotParseResponse) }
                let updated = Snapshot(fetchedAt: Date(), models: models)
                lock.withLock { snapshot = updated; failures.removeAll() }
                if let data = try? JSONEncoder().encode(updated) { userDefaults?.set(data, forKey: cacheKey) }
                await MainActor.run { objectWillChange.send() }
            } catch {
                lock.withLock {
                    failures = failures.filter { now.timeIntervalSince($0.value) < 60 }
                    failures[identity] = Date()
                }
                return
            }
        }
        if lock.withLock({ failures[identity].map { Date().timeIntervalSince($0) < 60 } ?? false }) { return }
        if let requestedModel, !requestedModel.isEmpty, model(requestedModel) == nil {
            await resolveModel(requestedModel, apiKey: apiKey, identity: identity)
        }
    }

    private func resolveModel(_ model: String, apiKey: String, identity: String) async {
        let key = identity + "\u{0}" + model
        if lock.withLock({ failures[key].map { Date().timeIntervalSince($0) < 60 } ?? false }) { return }
        do {
            let models = try await fetcher.fetchModel(session: session, apiKey: apiKey, identity: key, model: model)
            let updated = lock.withLock {
                var combined = snapshot?.models ?? [:]
                combined.merge(models) { _, new in new }
                let updated = Snapshot(fetchedAt: snapshot?.fetchedAt ?? Date(), models: combined)
                snapshot = updated
                failures[key] = nil
                return updated
            }
            if let data = try? JSONEncoder().encode(updated) { userDefaults?.set(data, forKey: cacheKey) }
            await MainActor.run { objectWillChange.send() }
        } catch { lock.withLock { failures[key] = Date() } }
    }

    private actor Fetcher {
        private var pending: [String: Task<[String: AnthropicModelReasoning], Error>] = [:]

        func fetchModel(session: URLSession, apiKey: String, identity: String, model: String) async throws -> [String: AnthropicModelReasoning] {
            if let task = pending[identity] { return try await task.value }
            let task = Task {
                var components = URLComponents(string: "https://api.anthropic.com")!
                let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
                guard let encoded = model.addingPercentEncoding(withAllowedCharacters: allowed) else { throw URLError(.badURL) }
                components.percentEncodedPath = "/v1/models/" + encoded
                var request = URLRequest(url: components.url!)
                request.timeoutInterval = 15
                request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
                request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
                let (data, response) = try await session.data(for: request)
                guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                      let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                    throw URLError(.badServerResponse)
                }
                var models = try AnthropicModelReasoning.parsePage(JSONSerialization.data(withJSONObject: ["data": [object], "has_more": false])).models
                guard let capability = models.values.first else { throw URLError(.cannotParseResponse) }
                models[model] = capability // Resolve aliases through the API, never by guessing names.
                return models
            }
            pending[identity] = task
            defer { pending[identity] = nil }
            return try await task.value
        }

        func fetch(session: URLSession, apiKey: String, identity: String) async throws -> [String: AnthropicModelReasoning] {
            if let task = pending[identity] { return try await task.value }
            let task = Task {
                var result: [String: AnthropicModelReasoning] = [:]
                var cursor: String?
                var seen: Set<String> = []
                for _ in 0..<100 {
                    var components = URLComponents(string: "https://api.anthropic.com/v1/models")!
                    components.queryItems = [URLQueryItem(name: "limit", value: "1000")]
                    if let cursor { components.queryItems?.append(URLQueryItem(name: "after_id", value: cursor)) }
                    var request = URLRequest(url: components.url!)
                    request.timeoutInterval = 15
                    request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
                    request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
                    let (data, response) = try await session.data(for: request)
                    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                        throw URLError(.badServerResponse)
                    }
                    let page = try AnthropicModelReasoning.parsePage(data)
                    result.merge(page.models) { _, new in new }
                    guard let next = page.next else { return result }
                    guard seen.insert(next).inserted else { throw URLError(.cannotParseResponse) }
                    cursor = next
                }
                throw URLError(.cannotParseResponse)
            }
            pending[identity] = task
            defer { pending[identity] = nil }
            return try await task.value
        }
    }
}
