//
//  DeepNestingDetector.swift
//  Tomo
//
//  Created by AI on 4/15/25.
//

import Foundation

enum DeepNestingDetector {
    private static let cacheLimit = 200
    private static var cache: [Int: Bool] = [:]
    private static var cacheKeyOrder: [Int] = []
    private static let cacheLock = NSLock()

    static func detectDeeplyNestedLists(in content: String) -> Bool {
        let key = content.hashValue

        cacheLock.lock()
        if let cached = cache[key] {
            cacheLock.unlock()
            return cached
        }
        cacheLock.unlock()

        let result = computeDeeplyNestedLists(in: content)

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

        return result
    }

    private static func computeDeeplyNestedLists(in content: String) -> Bool {
        let lines = content.components(separatedBy: .newlines)
        let maxAllowedDepth = 5 // More aggressive threshold for performance
        var maxDepth = 0
        var consecutiveIndentedLines = 0
        var lastIndentLevel = 0

        for line in lines {
            let trimmedLine = line.trimmingCharacters(in: .whitespaces)

            // Skip empty lines
            if trimmedLine.isEmpty {
                continue
            }

            // Check if this is a list item
            let isListItem = trimmedLine.hasPrefix("- ") || trimmedLine.hasPrefix("* ") ||
                trimmedLine.hasPrefix("+ ") || isNumberedListItem(trimmedLine)

            if isListItem {
                // Count leading spaces to determine nesting depth
                let leadingSpaces = line.prefix(while: { $0 == " " }).count
                let currentIndentLevel = leadingSpaces / 2 + 1 // Assuming 2 spaces per indent level

                maxDepth = max(maxDepth, currentIndentLevel)

                // Early detection: if we see consecutive lines with increasing indentation,
                // it's likely building up to deep nesting
                if currentIndentLevel > lastIndentLevel {
                    consecutiveIndentedLines += 1
                } else {
                    consecutiveIndentedLines = 0
                }

                lastIndentLevel = currentIndentLevel

                // Trigger early if we have multiple consecutive increasing indents
                // or if we've already exceeded the depth threshold
                if maxDepth > maxAllowedDepth || consecutiveIndentedLines >= 4 {
                    return true
                }
            } else {
                // Reset consecutive counter if we hit a non-list line
                consecutiveIndentedLines = 0
                lastIndentLevel = 0
            }
        }

        return false
    }

    private static func isNumberedListItem(_ line: String) -> Bool {
        // Check for numbered list items like "1. ", "10. ", etc.
        let pattern = "^\\d+\\. "
        return line.range(of: pattern, options: .regularExpression) != nil
    }
}
