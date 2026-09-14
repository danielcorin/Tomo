import Combine
import Foundation

struct OpenRouterModelReasoning: Codable, Equatable, Sendable {
    let efforts: [ReasoningEffort]
    let mandatory: Bool

    static func parseModels(_ data: Data) throws -> [String: Self] {
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let models = object["data"] as? [[String: Any]], !models.isEmpty else {
            throw OpenAIServiceError.apiError(message: "OpenRouter returned an invalid model catalog.")
        }
        var result: [String: Self] = [:]
        for model in models {
            guard let id = model["id"] as? String, !id.isEmpty else { continue }
            let reasoning = model["reasoning"] as? [String: Any] ?? [:]
            let mandatory = reasoning["mandatory"] as? Bool ?? false
            let accepted: [ReasoningEffort]
            if reasoning["supported_efforts"] is NSNull {
                accepted = ReasoningEffort.standardLevels
            } else {
                // OpenRouter publishes descending order, including any future effort names.
                accepted = (reasoning["supported_efforts"] as? [String] ?? [])
                    .reversed().compactMap(ReasoningEffort.init(rawValue:))
            }
            // Omitted means no effort selector; null means all gateway efforts.
            var seen: Set<ReasoningEffort> = []
            let efforts = accepted.filter { (!mandatory || $0 != .none) && seen.insert($0).inserted }
            result[id] = Self(efforts: efforts, mandatory: mandatory)
        }
        guard !result.isEmpty else {
            throw OpenAIServiceError.apiError(message: "OpenRouter returned an invalid model catalog.")
        }
        return result
    }
}

/// Public, credential-free metadata. Synchronous lookups keep provider snapshots usable
/// from both the main actor and headless inference; refreshes are coalesced and cached.
final class OpenRouterModelCatalog: ObservableObject, @unchecked Sendable {
    static let shared = OpenRouterModelCatalog(userDefaults: .standard)
    let objectWillChange = ObservableObjectPublisher()

    private struct Snapshot: Codable {
        var fetchedAt: Date
        var models: [String: OpenRouterModelReasoning]
    }

    private let lock = NSLock()
    private var snapshot: Snapshot?
    private var lastFailure: Date?
    private let session: URLSession
    private let userDefaults: UserDefaults?
    private let fetcher = Fetcher()
    private let cacheKey = "tomo.openRouter.reasoningCatalog.v1"

    init(session: URLSession = .shared, userDefaults: UserDefaults? = nil) {
        self.session = session
        self.userDefaults = userDefaults
        if let data = userDefaults?.data(forKey: cacheKey) {
            snapshot = try? JSONDecoder().decode(Snapshot.self, from: data)
        }
    }

    func model(_ id: String) -> OpenRouterModelReasoning? {
        lock.withLock { snapshot?.models[id] }
    }

    func refreshIfNeeded() async {
        let now = Date()
        let needsRefresh = lock.withLock {
            if let snapshot, now.timeIntervalSince(snapshot.fetchedAt) < 86_400 { return false }
            if let lastFailure, now.timeIntervalSince(lastFailure) < 60 { return false }
            return true
        }
        guard needsRefresh else { return }
        do {
            let data = try await fetcher.fetch(session: session)
            let updated = Snapshot(fetchedAt: Date(), models: try OpenRouterModelReasoning.parseModels(data))
            lock.withLock {
                snapshot = updated
                lastFailure = nil
            }
            if let encoded = try? JSONEncoder().encode(updated) { userDefaults?.set(encoded, forKey: cacheKey) }
            await MainActor.run { objectWillChange.send() }
        } catch {
            // A failed refresh keeps cached capabilities and never blocks a default request.
            lock.withLock { lastFailure = Date() }
        }
    }

    private actor Fetcher {
        private var pending: Task<Data, Error>?

        func fetch(session: URLSession) async throws -> Data {
            if let pending { return try await pending.value }
            let task = Task {
                var request = URLRequest(url: URL(string: "https://openrouter.ai/api/v1/models")!)
                request.timeoutInterval = 15
                let (data, response) = try await session.data(for: request)
                guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                    throw URLError(.badServerResponse)
                }
                return data
            }
            pending = task
            defer { pending = nil }
            return try await task.value
        }
    }
}
