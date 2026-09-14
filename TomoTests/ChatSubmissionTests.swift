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

    @Test func externalMessagePreservesTheUsersPendingDraft() {
        let viewModel = ChatViewModel()
        let pendingText = CapturedText(
            text: "unsent context",
            sourceApp: "Notes",
            bundleIdentifier: nil,
            timestamp: Date()
        )
        viewModel.newMessageText = "unsent draft"
        viewModel.selectedTexts = [pendingText]

        let committedMessage = viewModel.commitExternalUserMessage(
            text: "message from the CLI",
            images: []
        )

        #expect(committedMessage?.content == "message from the CLI")
        #expect(viewModel.messages.count == 1)
        #expect(viewModel.newMessageText == "unsent draft")
        #expect(viewModel.selectedTexts.count == 1)
        #expect(viewModel.selectedTexts[0].text == pendingText.text)
    }
}
