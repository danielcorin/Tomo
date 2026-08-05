import Foundation
import MarkdownUI
import Testing
@testable import Tomo

struct MarkdownContentCacheTests {
    @Test func unchangedMessageContentIsParsedOnlyOnce() {
        var parseCount = 0
        let cache = MarkdownContentCache(maxEntries: 2) { source in
            parseCount += 1
            return MarkdownContent(source)
        }
        let messageID = UUID()
        let key = MarkdownContentCache.Key(messageID: messageID, sectionIndex: 0)

        _ = cache.content(for: key, source: "A **long** assistant response")
        _ = cache.content(for: key, source: "A **long** assistant response")
        _ = cache.content(for: key, source: "A **long** assistant response")

        #expect(parseCount == 1)
    }

    @Test func streamingContentChangeReplacesParsedContent() {
        var parseCount = 0
        let cache = MarkdownContentCache(maxEntries: 2) { source in
            parseCount += 1
            return MarkdownContent(source)
        }
        let messageID = UUID()
        let key = MarkdownContentCache.Key(messageID: messageID, sectionIndex: 0)

        _ = cache.content(for: key, source: "Partial")
        _ = cache.content(for: key, source: "Partial response")
        _ = cache.content(for: key, source: "Partial response")

        #expect(parseCount == 2)
    }

    @Test func cacheIsBounded() {
        var parseCount = 0
        let cache = MarkdownContentCache(maxEntries: 2) { source in
            parseCount += 1
            return MarkdownContent(source)
        }
        let firstID = UUID()
        let firstKey = MarkdownContentCache.Key(messageID: firstID, sectionIndex: 0)

        _ = cache.content(for: firstKey, source: "First")
        _ = cache.content(for: .init(messageID: UUID(), sectionIndex: 0), source: "Second")
        _ = cache.content(for: .init(messageID: UUID(), sectionIndex: 0), source: "Third")
        _ = cache.content(for: firstKey, source: "First")

        #expect(parseCount == 4)
    }

    @Test func sectionsOfTheSameMessageAreCachedIndependently() {
        var parseCount = 0
        let cache = MarkdownContentCache(maxEntries: 2) { source in
            parseCount += 1
            return MarkdownContent(source)
        }
        let messageID = UUID()

        _ = cache.content(for: .init(messageID: messageID, sectionIndex: 0), source: "First")
        _ = cache.content(for: .init(messageID: messageID, sectionIndex: 1), source: "Second")
        _ = cache.content(for: .init(messageID: messageID, sectionIndex: 0), source: "First")

        #expect(parseCount == 2)
    }
}
