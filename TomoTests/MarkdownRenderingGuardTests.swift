import Testing
@testable import Tomo

struct MarkdownRenderingGuardTests {
    @Test func ordinaryMarkdownRendersNormally() {
        let content = """
        # Heading

        A paragraph with **bold**, _emphasis_, and [a link](https://example.com).

        - first
        - second
        """

        #expect(MarkdownRenderingGuard.fallbackReason(in: content) == nil)
    }

    @Test func deeplyNestedListFallsBackToPlaintext() {
        let content = """
        - level one
          - level two
            - level three
              - level four
        """

        #expect(MarkdownRenderingGuard.fallbackReason(in: content) == .deeplyNestedList)
    }

    @Test func hundredsOfSoftBreaksFallBackToPlaintext() {
        let content = Array(repeating: "line", count: 201).joined(separator: "\n")

        #expect(MarkdownRenderingGuard.fallbackReason(in: content) == .excessiveInlineContent)
    }

    @Test func contentBelowInlineNodeLimitRendersNormally() {
        let content = Array(repeating: "line", count: 200).joined(separator: "\n")

        #expect(MarkdownRenderingGuard.fallbackReason(in: content) == nil)
    }

    @Test func separateParagraphsDoNotAccumulateInlineNodeDepth() {
        let content = Array(repeating: "paragraph", count: 500).joined(separator: "\n\n")

        #expect(MarkdownRenderingGuard.fallbackReason(in: content) == nil)
    }

    @Test func largeFencedCodeBlockDoesNotAccumulateInlineNodeDepth() {
        let code = Array(repeating: "let value = **not markdown**", count: 500).joined(separator: "\n")
        let content = "```swift\n\(code)\n```"

        #expect(MarkdownRenderingGuard.fallbackReason(in: content) == nil)
    }

    @Test func manyInlineElementsFallBackToPlaintext() {
        let content = Array(repeating: "**value**", count: 201).joined(separator: " ")

        #expect(MarkdownRenderingGuard.fallbackReason(in: content) == .excessiveInlineContent)
    }

    @Test func escapedDelimitersDoNotInflateTheEstimate() {
        let content = Array(repeating: #"escaped \*value\*"#, count: 500).joined(separator: " ")

        #expect(MarkdownRenderingGuard.fallbackReason(in: content) == nil)
    }
}
