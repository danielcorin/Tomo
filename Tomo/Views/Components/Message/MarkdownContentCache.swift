import Foundation
import MarkdownUI

/// Keeps MarkdownUI's parsed representation stable across unrelated view updates.
///
/// A message row's hover state changes while it moves beneath a stationary pointer.
/// Without this cache, each transition reconstructs `Markdown` from a `String`, which
/// synchronously parses the entire message on the main thread. Entries are keyed by a
/// message's stable identity and replaced as streaming changes that message's content.
final class MarkdownContentCache {
    static let shared = MarkdownContentCache()

    struct Key: Hashable {
        let messageID: UUID
        let sectionIndex: Int
    }

    private struct Entry {
        let source: String
        let content: MarkdownContent
    }

    private let maxEntries: Int
    private let parser: (String) -> MarkdownContent
    private let lock = NSLock()
    private var entries: [Key: Entry] = [:]
    private var insertionOrder: [Key] = []

    init(
        maxEntries: Int = 200,
        parser: @escaping (String) -> MarkdownContent = { MarkdownContent($0) }
    ) {
        self.maxEntries = max(1, maxEntries)
        self.parser = parser
    }

    func content(for key: Key, source: String) -> MarkdownContent {
        lock.lock()
        defer { lock.unlock() }

        if let cached = entries[key], cached.source == source {
            return cached.content
        }

        let parsed = parser(source)
        if entries[key] == nil {
            insertionOrder.append(key)
        }
        entries[key] = Entry(source: source, content: parsed)

        while insertionOrder.count > maxEntries {
            let evictedKey = insertionOrder.removeFirst()
            entries.removeValue(forKey: evictedKey)
        }

        return parsed
    }
}
