import MarkdownUI
import Testing
@testable import Tomo

struct MarkdownContentChunkerTests {
    @Test func shortMarkdownRemainsOneSection() {
        let content = "# Heading\n\nA short paragraph."

        #expect(MarkdownContentChunker.sections(in: content, targetUTF8Count: 100) == [content])
    }

    @Test func longDocumentIsSplitWithoutLosingSourceText() {
        let content = (0 ..< 30)
            .map { "## Section \($0)\n\n" + String(repeating: "paragraph ", count: 10) + "\n\n" }
            .joined()

        let sections = MarkdownContentChunker.sections(in: content, targetUTF8Count: 300)

        #expect(sections.count > 1)
        #expect(sections.joined() == content)
    }

    @Test func independentSectionsPreserveRenderedHTML() {
        let content = (0 ..< 12)
            .map { index in
                """
                ## Section \(index)

                Paragraph \(index) includes **bold**, *emphasis*, and [a link](https://example.com/\(index)).

                ```swift
                let section = \(index)
                ```

                """
            }
            .joined()

        let sections = MarkdownContentChunker.sections(in: content, targetUTF8Count: 300)
        let completeHTML = MarkdownContent(content).renderHTML()
        let sectionHTML = sections.map { MarkdownContent($0).renderHTML() }.joined()

        #expect(sections.count > 1)
        #expect(sectionHTML == completeHTML)
    }

    @Test func fencedCodeBlockIsNeverSplit() {
        let code = String(repeating: "let value = 1\n\n", count: 100)
        let content = "Intro\n\n```swift\n\(code)```\n\nConclusion"

        let sections = MarkdownContentChunker.sections(in: content, targetUTF8Count: 100)
        let codeSection = sections.first { $0.contains("```swift") }

        #expect(codeSection?.contains("\n```\n") == true)
        #expect(sections.joined() == content)
    }

    @Test func looseListIsNeverSplitBetweenItems() {
        let item = String(repeating: "detail ", count: 30)
        let content = "- First \(item)\n\n- Second \(item)\n\n- Third \(item)"

        let sections = MarkdownContentChunker.sections(in: content, targetUTF8Count: 100)

        #expect(sections == [content])
    }

    @Test func blockquoteIsNeverSplitBetweenParagraphs() {
        let paragraph = String(repeating: "quoted ", count: 30)
        let content = "> \(paragraph)\n>\n> \(paragraph)"

        let sections = MarkdownContentChunker.sections(in: content, targetUTF8Count: 100)

        #expect(sections == [content])
    }

    @Test func referenceLinksKeepDocumentWideDefinitions() {
        let filler = String(repeating: "paragraph text\n\n", count: 30)
        let content = "Read [the guide][guide].\n\n\(filler)[guide]: https://example.com/guide"

        let sections = MarkdownContentChunker.sections(in: content, targetUTF8Count: 100)

        #expect(sections == [content])
    }
}
