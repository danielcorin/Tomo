import Testing
@testable import Tomo

struct ChatInputTextMetricsTests {
    @Test func emptyAndWhitespaceOnlyDraftsHaveNoContent() {
        #expect(!ChatInputTextMetrics.containsNonWhitespace(""))
        #expect(!ChatInputTextMetrics.containsNonWhitespace(" \n\t  "))
    }

    @Test func jsonDraftHasContent() {
        #expect(ChatInputTextMetrics.containsNonWhitespace(#"{"party":[]}"#))
    }

    @Test func textAttachmentIsSendableWithoutAnEditableDraft() {
        #expect(ChatInputTextMetrics.hasSendableContent("", hasAttachments: true))
        #expect(!ChatInputTextMetrics.hasSendableContent("", hasAttachments: false))
    }

    @Test func scrollIndicatorsAppearAfterSixLineBreaks() {
        #expect(!ChatInputTextMetrics.shouldShowScrollIndicators(for: "1\n2\n3\n4\n5\n6"))
        #expect(ChatInputTextMetrics.shouldShowScrollIndicators(for: "1\n2\n3\n4\n5\n6\n7"))
    }

    @Test func ordinaryDraftKeepsSelfSizingLayout() {
        let draft = """
        Please explain this:

        {"party": []}
        """

        #expect(!ChatInputTextMetrics.requiresBoundedLayout(for: draft))
    }

    @Test func largeJsonLikePasteUsesBoundedLayout() {
        let object = """
        {
          "speciesId": 59,
          "name": "ARCANINE",
          "moves": ["flamethrower", "crunch"]
        }
        """
        let payload = Array(repeating: object, count: 200).joined(separator: ",\n")

        #expect(ChatInputTextMetrics.requiresBoundedLayout(for: payload))
    }

    @Test func suppliedPayloadShapeBecomesATextAttachment() {
        let object = """
        {
          "speciesId": 59,
          "name": "ARCANINE",
          "ivs": [8, 15, 17, 31, 1, 7],
          "evs": [57, 113, 91, 57, 44, 80],
          "moves": [
            {"name": "flamethrower", "pp": 15, "maxPp": 15},
            {"name": "crunch", "pp": 15, "maxPp": 15}
          ]
        }
        """
        let payload = Array(repeating: object, count: 100).joined(separator: ",\n")

        #expect(ChatInputTextMetrics.shouldAttachPastedText(payload))
    }

    @Test func normalPasteRemainsEditableText() {
        let payload = """
        {
          "party": [{"name": "ARCANINE"}]
        }
        """

        #expect(!ChatInputTextMetrics.shouldAttachPastedText(payload))
    }

    @Test func manyShortLinesUseBoundedLayoutBelowByteThreshold() {
        let payload = Array(repeating: "x", count: 101).joined(separator: "\n")

        #expect(payload.utf8.count < 8 * 1024)
        #expect(ChatInputTextMetrics.requiresBoundedLayout(for: payload))
    }

    @Test func longSingleLineUsesBoundedLayout() {
        let payload = String(repeating: "x", count: 8 * 1024)

        #expect(ChatInputTextMetrics.requiresBoundedLayout(for: payload))
    }
}
