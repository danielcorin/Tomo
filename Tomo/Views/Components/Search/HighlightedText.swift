import SwiftUI

struct HighlightedText: View {
    let text: String
    let searchQuery: String
    let isCurrentMatch: Bool
    let matchRanges: [NSRange]
    let currentMatchRange: NSRange?
    let messageId: UUID
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Text(createAttributedString())
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func createAttributedString() -> AttributedString {
        guard !searchQuery.isEmpty else {
            return AttributedString(text)
        }

        var attributedString = AttributedString(text)

        // Apply highlighting to all matches
        for range in matchRanges {
            guard let swiftRange = Range(range, in: text),
                  let lowerBound = AttributedString.Index(swiftRange.lowerBound, within: attributedString),
                  let upperBound = AttributedString.Index(swiftRange.upperBound, within: attributedString)
            else {
                continue
            }

            let attributedRange = lowerBound ..< upperBound

            // Use yellow for current match, system highlight color for other matches
            let isCurrentMatchRange = (currentMatchRange == range && isCurrentMatch)
            let backgroundColor: Color = isCurrentMatchRange ? .yellow : Color(NSColor.selectedTextBackgroundColor)
            let textColor: Color = isCurrentMatchRange ? .black : Color(NSColor.selectedTextColor)

            attributedString[attributedRange].backgroundColor = backgroundColor
            attributedString[attributedRange].foregroundColor = textColor
        }

        return attributedString
    }
}

#Preview {
    VStack {
        HighlightedText(
            text: "This is a test message with some test words that might wrap to multiple lines depending on the container width",
            searchQuery: "test",
            isCurrentMatch: true,
            matchRanges: [NSRange(location: 10, length: 4), NSRange(location: 35, length: 4)],
            currentMatchRange: NSRange(location: 10, length: 4),
            messageId: UUID()
        )
        .frame(width: 300, height: 200)
        .border(Color.gray)

        HighlightedText(
            text: "Another message without matches",
            searchQuery: "hello",
            isCurrentMatch: false,
            matchRanges: [],
            currentMatchRange: nil,
            messageId: UUID()
        )
    }
    .padding()
}
