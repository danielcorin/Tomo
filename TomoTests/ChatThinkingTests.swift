import Foundation
import Testing
@testable import Tomo

@MainActor
struct ChatThinkingTests {
    @Test func thinkingIsNotSentBackAsConversationInput() throws {
        var answer = Message(role: .assistant, content: "Answer", messageImages: [])
        answer.thinking = "Provider summary"
        let messages = OpenAIMessageConverter().convertToOpenAIMessages([answer], systemPrompt: "")
        let json = String(data: try JSONEncoder().encode(messages), encoding: .utf8) ?? ""
        #expect(json.contains("Answer"))
        #expect(!json.contains("Provider summary"))
        answer.content = ""
        #expect(OpenAIMessageConverter().convertToOpenAIMessages([answer], systemPrompt: "").isEmpty)
    }

    @Test(arguments: [false, true], ["reasoning_content", "reasoning", "reasoning_details"])
    func thinkingStreamsSeparatelyAndSurvivesStoppingBeforeTheAnswer(cancel: Bool, field: String) async throws {
        // The answer waits for the test to open this gate, never for a fixed delay: a loaded CI
        // runner can take longer than any delay to deliver the thinking chunk.
        let (answerGate, openAnswerGate) = AsyncStream<Void>.makeStream()
        defer { openAnswerGate.finish() }
        let server = try LocalHTTPServer(port: 0) { _ in
            let stream = AsyncThrowingStream<Data, Error> { continuation in
                let task = Task {
                    let value: Any = field == "reasoning_details"
                        ? [["type": "reasoning.summary", "summary": "Summary"]] : "Summary"
                    let object: [String: Any] = ["choices": [["index": 0, "delta": [field: value]]]]
                    let json = try! JSONSerialization.data(withJSONObject: object)
                    continuation.yield(Data("data: ".utf8) + json + Data("\n\n".utf8))
                    for await _ in answerGate {}
                    guard !Task.isCancelled else { return continuation.finish(throwing: CancellationError()) }
                    continuation.yield(Data("data: {\"choices\":[{\"index\":0,\"delta\":{\"content\":\"Answer\"}}]}\n\ndata: [DONE]\n\n".utf8))
                    continuation.finish()
                }
                continuation.onTermination = { _ in task.cancel() }
            }
            return LocalHTTPResponse(statusCode: 200, headers: ["Content-Type": "text/event-stream"], body: .stream(stream))
        }
        defer { server.stop() }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            server.start { continuation.resume(with: $0) }
        }
        let port = try #require(server.boundPort)
        let service = OpenAIService.createTemporary(apiKey: "fixture", baseURL: "http://127.0.0.1:\(port)/v1", model: "fixture")
        let viewModel = ChatViewModel()
        viewModel.messages = [Message(role: .user, content: "Question", messageImages: [])]
        let controller = ChatStreamingController(viewModel: viewModel)
        await controller.startStreamingResponse(overrides: ChatRequestOverrides(service: service, modelName: "fixture", systemPrompt: "", personaID: nil))
        let deadline = Date().addingTimeInterval(10)
        while viewModel.messages.last?.thinking.isEmpty == true && viewModel.isProcessing && Date() < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(viewModel.messages.last?.thinking == "Summary")
        #expect(viewModel.messages.last?.content == "")
        #expect(viewModel.messages.last?.isThinking == true)
        if cancel {
            await controller.truncateResponseAndWait()
        } else {
            openAnswerGate.finish()
            await controller.streamingTask?.value
        }
        #expect(viewModel.messages.count == 2)
        #expect(viewModel.messages.last?.thinking == "Summary")
        #expect(viewModel.messages.last?.content == (cancel ? "" : "Answer"))
        #expect(viewModel.messages.last?.wasTruncated == cancel)
        #expect(viewModel.messages.last?.isThinking == false)
        #expect(!viewModel.isProcessing)
    }
}
