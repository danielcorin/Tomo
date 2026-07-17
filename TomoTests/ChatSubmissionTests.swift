import Foundation
import Testing
@testable import Tomo

@MainActor
struct ChatSubmissionTests {
    @Test func committingLargeAttachmentUpdatesConversationSynchronously() {
        let viewModel = ChatViewModel()
        let payload = String(repeating: #"{"speciesId":59,"name":"ARCANINE"}"#, count: 10_000)
        viewModel.selectedTexts = [
            CapturedText(
                text: payload,
                sourceApp: "Pasteboard",
                bundleIdentifier: nil,
                timestamp: Date()
            ),
        ]

        let committedMessage = viewModel.commitPendingUserMessage()

        #expect(committedMessage != nil)
        #expect(viewModel.messages.count == 1)
        #expect(viewModel.messages[0].texts.first?.text == payload)
        #expect(viewModel.selectedTexts.isEmpty)
        #expect(viewModel.newMessageText.isEmpty)
        #expect(!viewModel.isProcessing)
    }
}
