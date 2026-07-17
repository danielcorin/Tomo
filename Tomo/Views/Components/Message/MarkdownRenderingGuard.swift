//
//  MarkdownRenderingGuard.swift
//  Tomo
//

import Foundation

enum MarkdownRenderingFallbackReason: Equatable {
    case deeplyNestedList
    case excessiveInlineContent
}

/// Prevents known pathological Markdown structures from reaching MarkdownUI.
///
/// MarkdownUI 2.4.1 constructs each paragraph by repeatedly concatenating
/// SwiftUI `Text` values. A paragraph with hundreds of soft breaks or inline
/// elements therefore becomes a deeply recursive `ConcatenatedTextStorage`
/// tree and can overflow the main-thread stack during layout.
enum MarkdownRenderingGuard {
    private enum AnalysisResult {
        case safe
        case fallback(MarkdownRenderingFallbackReason)

        var fallbackReason: MarkdownRenderingFallbackReason? {
            switch self {
            case .safe:
                return nil
            case .fallback(let reason):
                return reason
            }
        }
    }

    private struct CacheKey: Hashable {
        let contentHash: Int
        let utf8Count: Int

        init(content: String) {
            contentHash = content.hashValue
            utf8Count = content.utf8.count
        }
    }

    private struct Fence {
        let marker: Character
        let length: Int
    }

    private static let cacheLimit = 200
    private static let maximumEstimatedInlineNodesPerBlock = 400
    private static var cache: [CacheKey: AnalysisResult] = [:]
    private static var cacheKeyOrder: [CacheKey] = []
    private static let cacheLock = NSLock()

    static func fallbackReason(in content: String) -> MarkdownRenderingFallbackReason? {
        let key = CacheKey(content: content)

        cacheLock.lock()
        if let cached = cache[key] {
            cacheLock.unlock()
            return cached.fallbackReason
        }
        cacheLock.unlock()

        let result = analyze(content)

        cacheLock.lock()
        if cache[key] == nil {
            cache[key] = result
            cacheKeyOrder.append(key)
            if cacheKeyOrder.count > cacheLimit {
                let evicted = cacheKeyOrder.removeFirst()
                cache.removeValue(forKey: evicted)
            }
        }
        cacheLock.unlock()

        return result.fallbackReason
    }

    private static func analyze(_ content: String) -> AnalysisResult {
        if containsDeeplyNestedList(in: content) {
            return .fallback(.deeplyNestedList)
        }

        if containsExcessiveInlineContent(in: content) {
            return .fallback(.excessiveInlineContent)
        }

        return .safe
    }

    private static func containsDeeplyNestedList(in content: String) -> Bool {
        let lines = content.components(separatedBy: .newlines)
        let maxAllowedDepth = 5
        var maxDepth = 0
        var consecutiveIndentedLines = 0
        var lastIndentLevel = 0

        for line in lines {
            let trimmedLine = line.trimmingCharacters(in: .whitespaces)
            if trimmedLine.isEmpty {
                continue
            }

            let isListItem = trimmedLine.hasPrefix("- ") || trimmedLine.hasPrefix("* ") ||
                trimmedLine.hasPrefix("+ ") || isNumberedListItem(trimmedLine)

            if isListItem {
                let leadingSpaces = line.prefix(while: { $0 == " " }).count
                let currentIndentLevel = leadingSpaces / 2 + 1

                maxDepth = max(maxDepth, currentIndentLevel)
                if currentIndentLevel > lastIndentLevel {
                    consecutiveIndentedLines += 1
                } else {
                    consecutiveIndentedLines = 0
                }

                lastIndentLevel = currentIndentLevel

                if maxDepth > maxAllowedDepth || consecutiveIndentedLines >= 4 {
                    return true
                }
            } else {
                consecutiveIndentedLines = 0
                lastIndentLevel = 0
            }
        }

        return false
    }

    private static func containsExcessiveInlineContent(in content: String) -> Bool {
        var estimatedInlineNodes = 0
        var blockHasContent = false
        var activeFence: Fence?

        for line in content.components(separatedBy: .newlines) {
            if let fence = activeFence {
                if closesFence(line, fence: fence) {
                    activeFence = nil
                }
                continue
            }

            if let fence = openingFence(in: line) {
                activeFence = fence
                estimatedInlineNodes = 0
                blockHasContent = false
                continue
            }

            if line.trimmingCharacters(in: .whitespaces).isEmpty {
                estimatedInlineNodes = 0
                blockHasContent = false
                continue
            }

            if blockHasContent {
                estimatedInlineNodes += 1 // The soft break before this line.
            }
            estimatedInlineNodes += 1 // The line's base text node.
            estimatedInlineNodes += inlineDelimiterRunCount(in: line)
            blockHasContent = true

            if estimatedInlineNodes > maximumEstimatedInlineNodesPerBlock {
                return true
            }
        }

        return false
    }

    private static func inlineDelimiterRunCount(in line: String) -> Int {
        let delimiters: Set<Character> = ["*", "_", "~", "`", "[", "]", "<", ">"]
        var count = 0
        var previousDelimiter: Character?
        var isEscaped = false

        for character in line {
            if isEscaped {
                isEscaped = false
                previousDelimiter = nil
                continue
            }

            if character == "\\" {
                isEscaped = true
                previousDelimiter = nil
                continue
            }

            guard delimiters.contains(character) else {
                previousDelimiter = nil
                continue
            }

            if previousDelimiter != character {
                count += 1
            }
            previousDelimiter = character
        }

        return count
    }

    private static func openingFence(in line: String) -> Fence? {
        let indentation = line.prefix(while: { $0 == " " }).count
        guard indentation <= 3 else {
            return nil
        }

        let trimmed = line.dropFirst(indentation)
        guard let marker = trimmed.first, marker == "`" || marker == "~" else {
            return nil
        }

        let length = trimmed.prefix(while: { $0 == marker }).count
        guard length >= 3 else {
            return nil
        }

        return Fence(marker: marker, length: length)
    }

    private static func closesFence(_ line: String, fence: Fence) -> Bool {
        let indentation = line.prefix(while: { $0 == " " }).count
        guard indentation <= 3 else {
            return false
        }

        let trimmed = line.dropFirst(indentation)
        let markerLength = trimmed.prefix(while: { $0 == fence.marker }).count
        guard markerLength >= fence.length else {
            return false
        }

        return trimmed.dropFirst(markerLength).allSatisfy(\.isWhitespace)
    }

    private static func isNumberedListItem(_ line: String) -> Bool {
        line.range(of: "^\\d+\\. ", options: .regularExpression) != nil
    }
}
