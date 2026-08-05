import Foundation

/// Divides long Markdown documents into bounded rendering units at safe,
/// top-level blank-line boundaries. Each section can then be prefetched and
/// discarded independently by a `LazyVStack` while scrolling.
enum MarkdownContentChunker {
    static let targetUTF8Count = 2_000

    private struct Fence {
        let marker: Character
        let length: Int
    }

    private struct Line {
        let range: Range<String.Index>
        let body: Substring
    }

    static func sections(in content: String, targetUTF8Count: Int = targetUTF8Count) -> [String] {
        guard content.utf8.count > targetUTF8Count,
              !containsReferenceLinkDefinition(in: content) else {
            return [content]
        }

        let lines = lines(in: content)
        var sections: [String] = []
        var sectionStart = content.startIndex
        var sectionUTF8Count = 0
        var activeFence: Fence?

        for (index, line) in lines.enumerated() {
            sectionUTF8Count += content[line.range].utf8.count

            if let fence = activeFence {
                if closesFence(line.body, fence: fence) {
                    activeFence = nil
                }
                continue
            }

            if let fence = openingFence(in: line.body) {
                activeFence = fence
                continue
            }

            guard sectionUTF8Count >= targetUTF8Count,
                  line.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  isSafeBoundary(after: index, in: lines) else {
                continue
            }

            let sectionEnd = line.range.upperBound
            sections.append(String(content[sectionStart ..< sectionEnd]))
            sectionStart = sectionEnd
            sectionUTF8Count = 0
        }

        if sectionStart < content.endIndex {
            sections.append(String(content[sectionStart...]))
        }

        return sections.isEmpty ? [content] : sections
    }

    private static func lines(in content: String) -> [Line] {
        var result: [Line] = []
        var lineStart = content.startIndex

        while lineStart < content.endIndex {
            if let newline = content[lineStart...].firstIndex(of: "\n") {
                let lineEnd = content.index(after: newline)
                result.append(Line(
                    range: lineStart ..< lineEnd,
                    body: content[lineStart ..< newline]
                ))
                lineStart = lineEnd
            } else {
                result.append(Line(
                    range: lineStart ..< content.endIndex,
                    body: content[lineStart...]
                ))
                lineStart = content.endIndex
            }
        }

        return result
    }

    private static func isSafeBoundary(after index: Int, in lines: [Line]) -> Bool {
        guard let previous = nearestNonemptyLine(before: index, in: lines),
              let next = nearestNonemptyLine(after: index, in: lines) else {
            return false
        }

        let previousTrimmed = previous.trimmingCharacters(in: .whitespaces)
        let nextTrimmed = next.trimmingCharacters(in: .whitespaces)

        if previousTrimmed.hasPrefix(">") || nextTrimmed.hasPrefix(">") {
            return false
        }

        if isIndented(previous) || isIndented(next) {
            return false
        }

        if isListItem(previousTrimmed), isListItem(nextTrimmed) {
            return false
        }

        return true
    }

    private static func nearestNonemptyLine(before index: Int, in lines: [Line]) -> Substring? {
        guard index > 0 else { return nil }

        for candidateIndex in stride(from: index - 1, through: 0, by: -1) {
            let candidate = lines[candidateIndex].body
            if !candidate.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return candidate
            }
        }

        return nil
    }

    private static func nearestNonemptyLine(after index: Int, in lines: [Line]) -> Substring? {
        guard index + 1 < lines.count else { return nil }

        for candidateIndex in (index + 1) ..< lines.count {
            let candidate = lines[candidateIndex].body
            if !candidate.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return candidate
            }
        }

        return nil
    }

    private static func isIndented(_ line: Substring) -> Bool {
        line.first == " " || line.first == "\t"
    }

    private static func isListItem(_ line: String) -> Bool {
        line.hasPrefix("- ") || line.hasPrefix("* ") || line.hasPrefix("+ ") ||
            line.range(of: #"^\d+[.)] "#, options: .regularExpression) != nil
    }

    private static func containsReferenceLinkDefinition(in content: String) -> Bool {
        content.range(
            of: #"(?m)^ {0,3}\[[^\]]+\]:\s*\S+"#,
            options: .regularExpression
        ) != nil
    }

    private static func openingFence(in line: Substring) -> Fence? {
        let indentation = line.prefix(while: { $0 == " " }).count
        guard indentation <= 3 else { return nil }

        let trimmed = line.dropFirst(indentation)
        guard let marker = trimmed.first, marker == "`" || marker == "~" else {
            return nil
        }

        let length = trimmed.prefix(while: { $0 == marker }).count
        return length >= 3 ? Fence(marker: marker, length: length) : nil
    }

    private static func closesFence(_ line: Substring, fence: Fence) -> Bool {
        let indentation = line.prefix(while: { $0 == " " }).count
        guard indentation <= 3 else { return false }

        let trimmed = line.dropFirst(indentation)
        let markerLength = trimmed.prefix(while: { $0 == fence.marker }).count
        guard markerLength >= fence.length else { return false }

        return trimmed.dropFirst(markerLength).allSatisfy(\.isWhitespace)
    }
}
