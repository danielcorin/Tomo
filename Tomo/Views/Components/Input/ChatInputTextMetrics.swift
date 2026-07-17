import Foundation

enum ChatInputTextMetrics {
    private static let boundedLayoutByteThreshold = 8 * 1024
    private static let boundedLayoutLineBreakThreshold = 100
    private static let attachmentByteThreshold = 32 * 1024
    private static let attachmentLineBreakThreshold = 500

    static func containsNonWhitespace(_ text: String) -> Bool {
        text.contains { !$0.isWhitespace }
    }

    static func hasSendableContent(_ text: String, hasAttachments: Bool) -> Bool {
        containsNonWhitespace(text) || hasAttachments
    }

    static func shouldShowScrollIndicators(for text: String) -> Bool {
        containsAtLeastLineBreaks(6, in: text)
    }

    static func requiresBoundedLayout(for text: String) -> Bool {
        text.utf8.count >= boundedLayoutByteThreshold ||
            containsAtLeastLineBreaks(boundedLayoutLineBreakThreshold, in: text)
    }

    static func shouldAttachPastedText(_ text: String) -> Bool {
        text.utf8.count >= attachmentByteThreshold ||
            containsAtLeastLineBreaks(attachmentLineBreakThreshold, in: text)
    }

    private static func containsAtLeastLineBreaks(_ target: Int, in text: String) -> Bool {
        var lineBreakCount = 0

        for character in text where character.isNewline {
            lineBreakCount += 1
            if lineBreakCount >= target {
                return true
            }
        }

        return false
    }
}
