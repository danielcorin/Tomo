import Foundation
import SQLite3
import SwiftOpenAI
import Testing
@testable import Tomo

// MARK: - Fixtures

private func makeStore() throws -> ConversationHistoryStore {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("tomo-history-\(UUID().uuidString.prefix(8))", isDirectory: true)
    return ConversationHistoryStore(url: directory.appendingPathComponent("history.sqlite"))
}

private let base = Date(timeIntervalSince1970: 1_796_810_400) // 2026-12-09 10:00 UTC

private func message(
    _ role: String,
    _ content: String,
    at offset: TimeInterval = 0,
    thinking: String = "",
    model: String? = nil,
    texts: [TomoCapturedText] = [],
    images: Int = 0
) -> HistoryMessageRecord {
    HistoryMessageRecord(
        id: UUID(),
        role: role,
        content: content,
        thinking: thinking,
        timestamp: base.addingTimeInterval(offset),
        model: model,
        imageCount: images,
        capturedTexts: texts
    )
}

private func conversation(
    _ id: UUID,
    source: TomoHistorySource = .ui,
    _ messages: [HistoryMessageRecord]
) -> HistoryConversationRecord {
    HistoryConversationRecord(id: id, source: source, messages: messages)
}

private func conversation(
    source: TomoHistorySource = .ui,
    _ messages: [HistoryMessageRecord]
) -> HistoryConversationRecord {
    HistoryConversationRecord(id: UUID(), source: source, messages: messages)
}

private func uuid(_ prefix: String) -> UUID {
    let hex = (prefix + String(repeating: "0", count: 32)).prefix(32)
    let parts = [hex.prefix(8), hex.dropFirst(8).prefix(4), hex.dropFirst(12).prefix(4),
                 hex.dropFirst(16).prefix(4), hex.dropFirst(20)]
    return UUID(uuidString: parts.joined(separator: "-"))!
}

// MARK: - Store

struct ConversationHistoryStoreTests {
    @Test func snapshotRoundTripKeepsEveryField() throws {
        let store = try makeStore()
        let id = UUID()
        let persona = UUID()
        var answer = message("assistant", "Use a token bucket.", at: 5, thinking: "Rate limits…", model: "gpt-4o")
        answer.personaID = persona
        answer.personaName = "Reviewer"
        answer.wasTruncated = true
        let question = message(
            "user", "How do I rate limit?", texts: [TomoCapturedText(sourceApp: "Safari", text: "429 Too Many")],
            images: 2
        )
        try store.save(conversation(id, [question, answer]), now: base.addingTimeInterval(10))

        let saved = try store.conversation(id: id.uuidString)
        #expect(saved.summary.id == id.uuidString.lowercased())
        #expect(saved.summary.title == "How do I rate limit?")
        #expect(saved.summary.messageCount == 2)
        #expect(saved.summary.models == ["gpt-4o"])
        #expect(saved.summary.createdAt == base)
        #expect(saved.summary.updatedAt == base.addingTimeInterval(10))
        #expect(saved.messages.map(\.role) == ["user", "assistant"])
        #expect(saved.messages[0].imageCount == 2)
        #expect(saved.messages[0].capturedTexts == [TomoCapturedText(sourceApp: "Safari", text: "429 Too Many")])
        #expect(saved.messages[0].thinking == nil)
        #expect(saved.messages[1].thinking == "Rate limits…")
        #expect(saved.messages[1].personaID == persona.uuidString.lowercased())
        #expect(saved.messages[1].personaName == "Reviewer")
        #expect(saved.messages[1].wasTruncated)
    }

    @Test func newSnapshotReplacesMessagesAndSearchIndex() throws {
        let store = try makeStore()
        let id = UUID()
        try store.save(conversation(id, [
            message("user", "first question"), message("assistant", "obsolete answer"),
            message("user", "second question"), message("assistant", "another answer"),
        ]))
        try store.save(conversation(id, [message("user", "first question"), message("assistant", "regenerated answer")]))

        #expect(try store.conversation(id: id.uuidString).messages.map(\.content) == ["first question", "regenerated answer"])
        #expect(try store.search(TomoHistoryQuery(text: "obsolete")).isEmpty)
        #expect(try store.search(TomoHistoryQuery(text: "regenerated")).count == 1)
        #expect(try store.list(TomoHistoryQuery()).count == 1)
    }

    @Test func emptySnapshotAndDeleteRemoveTheConversation() throws {
        let store = try makeStore()
        let first = UUID()
        let second = UUID()
        try store.save(conversation(first, [message("user", "alpha")]))
        try store.save(conversation(second, [message("user", "beta")]))

        try store.save(conversation(first, []))
        #expect(throws: CompanionError.self) { try store.conversation(id: first.uuidString) }

        #expect(try store.deleteConversations([second.uuidString]) == 1)
        #expect(try store.list(TomoHistoryQuery()).isEmpty)
        #expect(try store.search(TomoHistoryQuery(text: "beta")).isEmpty)
    }

    @Test func identifiersResolveByLastFullIDOrUniquePrefix() throws {
        let store = try makeStore()
        #expect(throws: CompanionError.self) { try store.resolveIdentifier("last") }

        let older = uuid("abcdef01")
        let newer = uuid("abcdef02")
        try store.save(conversation(older, [message("user", "one")]), now: base)
        try store.save(conversation(newer, [message("user", "two")]), now: base.addingTimeInterval(60))

        #expect(try store.resolveIdentifier("last") == newer.uuidString.lowercased())
        #expect(try store.resolveIdentifier("ABCDEF01") == older.uuidString.lowercased())
        #expect(try store.resolveIdentifier(newer.uuidString) == newer.uuidString.lowercased())

        func code(_ token: String) -> String? {
            do { _ = try store.resolveIdentifier(token); return nil } catch let error as CompanionError { return error.code } catch { return "other" }
        }
        #expect(code("abcdef") == "invalid_argument") // ambiguous
        #expect(code("abc") == "invalid_argument") // too short
        #expect(code("not-an-id") == "invalid_argument")
        #expect(code("ffffff") == "not_found")
    }

    @Test func listFiltersAndOrdersByRecentActivity() throws {
        let store = try makeStore()
        try store.save(conversation(source: .ui, [message("user", "ui chat"), message("assistant", "a", model: "gpt-4o")]), now: base)
        try store.save(
            conversation(source: .headless, [message("user", "cli run", at: 100), message("assistant", "b", at: 100, model: "claude-sonnet")]),
            now: base.addingTimeInterval(100)
        )
        try store.save(conversation(source: .ui, [message("user", "latest", at: 200)]), now: base.addingTimeInterval(200))

        #expect(try store.list(TomoHistoryQuery()).map(\.title) == ["latest", "cli run", "ui chat"])
        #expect(try store.list(TomoHistoryQuery(limit: 1)).map(\.title) == ["latest"])
        #expect(try store.list(TomoHistoryQuery(source: .headless)).map(\.title) == ["cli run"])
        #expect(try store.list(TomoHistoryQuery(model: "SONNET")).map(\.title) == ["cli run"])
        #expect(try store.list(TomoHistoryQuery(since: base.addingTimeInterval(50))).map(\.title) == ["latest", "cli run"])
        #expect(try store.list(TomoHistoryQuery(until: base.addingTimeInterval(50))).map(\.title) == ["ui chat"])
    }

    @Test func newerSchemaIsRefusedRatherThanRewritten() throws {
        let store = try makeStore()
        try store.save(conversation([message("user", "hello")]))
        var database: OpaquePointer?
        #expect(sqlite3_open(store.url.path, &database) == SQLITE_OK)
        #expect(sqlite3_exec(database, "PRAGMA user_version = 99", nil, nil, nil) == SQLITE_OK)
        sqlite3_close(database)

        let reopened = ConversationHistoryStore(url: store.url)
        #expect(throws: CompanionError.self) { try reopened.list(TomoHistoryQuery()) }
    }

    @Test func databaseIsPrivateToTheUser() throws {
        let store = try makeStore()
        try store.save(conversation([message("user", "secret")]))
        let attributes = try FileManager.default.attributesOfItem(atPath: store.url.path)
        #expect((attributes[.posixPermissions] as? Int) == 0o600)
    }
}

// MARK: - Search

struct ConversationHistorySearchTests {
    private func seededStore() throws -> (ConversationHistoryStore, ui: UUID, cli: UUID) {
        let store = try makeStore()
        let ui = UUID()
        let cli = UUID()
        try store.save(conversation(ui, source: .ui, [
            message("user", "How should I export the café report?", texts: [TomoCapturedText(sourceApp: "Notes", text: "quarterly numbers")]),
            message("assistant", "Exporting to CSV works; exports keep formatting.", at: 5, thinking: "consider spreadsheets", model: "gpt-4o"),
        ]), now: base.addingTimeInterval(5))
        try store.save(conversation(cli, source: .headless, [
            message("user", "Summarize the C++ build log", at: 3_600),
            message("assistant", "The linker failed on export symbols.", at: 3_605, model: "claude-sonnet"),
        ]), now: base.addingTimeInterval(3_605))
        return (store, ui, cli)
    }

    @Test func plainQueriesMatchStemsAccentsPhrasesAndPrefixes() throws {
        let (store, _, _) = try seededStore()
        #expect(try store.search(TomoHistoryQuery(text: "exporting")).count == 3)
        #expect(try store.search(TomoHistoryQuery(text: "cafe report")).count == 1)
        #expect(try store.search(TomoHistoryQuery(text: "\"keep formatting\"")).count == 1)
        #expect(try store.search(TomoHistoryQuery(text: "\"formatting keep\"")).isEmpty)
        #expect(try store.search(TomoHistoryQuery(text: "spread*")).isEmpty) // thinking is opt-in
        #expect(try store.search(TomoHistoryQuery(text: "spread*", includeThinking: true)).count == 1)
        #expect(try store.search(TomoHistoryQuery(text: "quarterly")).count == 1) // captured text
    }

    @Test func punctuationNeverBreaksAPlainQuery() throws {
        let (store, _, _) = try seededStore()
        for text in ["C++ build", "\"unterminated phrase", "AND OR NOT", "(export)", "col:umn", "export*:"] {
            #expect(throws: Never.self) { try store.search(TomoHistoryQuery(text: text)) }
        }
        #expect(try store.search(TomoHistoryQuery(text: "C++ build")).count == 1)
        #expect(throws: CompanionError.self) { try store.search(TomoHistoryQuery(text: "+++")) }
    }

    @Test func rawSyntaxPassesThroughAndReportsErrors() throws {
        let (store, _, _) = try seededStore()
        #expect(try store.search(TomoHistoryQuery(text: "linker OR café", raw: true)).count == 2)
        #expect(try store.search(TomoHistoryQuery(text: "export NOT linker", raw: true)).count == 2)
        #expect {
            try store.search(TomoHistoryQuery(text: "\"open", raw: true))
        } throws: { ($0 as? CompanionError)?.code == "invalid_argument" }
    }

    @Test func filtersNarrowMatches() throws {
        let (store, ui, cli) = try seededStore()
        let roleMatches = try store.search(TomoHistoryQuery(text: "export", role: "user"))
        #expect(roleMatches.map(\.conversationID) == [ui.uuidString.lowercased()])
        #expect(try store.search(TomoHistoryQuery(text: "export", source: .headless)).map(\.conversationID) == [cli.uuidString.lowercased()])
        #expect(try store.search(TomoHistoryQuery(text: "export", model: "claude")).map(\.conversationID) == [cli.uuidString.lowercased()])
        #expect(try store.search(TomoHistoryQuery(text: "export", since: base.addingTimeInterval(3_000))).count == 1)
        #expect(try store.search(TomoHistoryQuery(text: "export", until: base.addingTimeInterval(60))).count == 2)
    }

    @Test func matchesCarryHighlightedExcerptsAndGroupByConversation() throws {
        let (store, ui, _) = try seededStore()
        let matches = try store.search(TomoHistoryQuery(text: "linker"))
        #expect(matches.count == 1)
        #expect(matches[0].excerpt.contains("\(TomoHistoryMatch.highlightStart)linker\(TomoHistoryMatch.highlightEnd)"))
        #expect(matches[0].plainExcerpt == "The linker failed on export symbols.")
        #expect(matches[0].source == .headless)
        #expect(matches[0].model == "claude-sonnet")

        let grouped = try store.search(TomoHistoryQuery(text: "export", groupByConversation: true))
        #expect(grouped.count == 2)
        #expect(grouped.first { $0.conversationID == ui.uuidString.lowercased() }?.matchCount == 2)
        #expect(try store.search(TomoHistoryQuery(text: "export", groupByConversation: true, limit: 1)).count == 1)
        #expect(try store.search(TomoHistoryQuery(text: "export", limit: 2)).count == 2)
    }

    @Test func rankingPutsStrongerMatchesFirst() throws {
        let store = try makeStore()
        try store.save(conversation([message("user", "deploy notes: we talked about lunch, travel, and then deploy")]))
        try store.save(conversation([message("user", "deploy deploy deploy")]))
        let matches = try store.search(TomoHistoryQuery(text: "deploy"))
        #expect(matches.first?.plainExcerpt == "deploy deploy deploy")
    }

    @Test func exportSelectionsUseIDsQueriesFiltersOrEverything() throws {
        let (store, ui, cli) = try seededStore()
        let uiID = ui.uuidString.lowercased()
        let cliID = cli.uuidString.lowercased()
        #expect(try store.exportIdentifiers(TomoHistoryQuery(identifiers: [cliID, String(uiID.prefix(8)), cliID])) == [cliID, uiID])
        #expect(try store.exportIdentifiers(TomoHistoryQuery(all: true)) == [uiID, cliID])
        #expect(try store.exportIdentifiers(TomoHistoryQuery(text: "linker")) == [cliID])
        #expect(try store.exportIdentifiers(TomoHistoryQuery(text: "export", role: "user")) == [uiID])
        #expect(try store.exportIdentifiers(TomoHistoryQuery(source: .ui)) == [uiID])
        #expect(try store.exportIdentifiers(TomoHistoryQuery(all: true, limit: 1)) == [uiID])
    }
}

// MARK: - Recording

@MainActor
struct ConversationHistoryRecordingTests {
    private func settle() async throws {
        try await Task.sleep(for: .milliseconds(600))
    }

    @Test func savesOnceTheConversationSettles() async throws {
        let store = try makeStore()
        let viewModel = ChatViewModel(historyRecorder: ConversationHistoryRecorder(store: store, isEnabled: { true }))
        viewModel.messages = [Message(role: .user, content: "streaming question", messageImages: [])]
        viewModel.isProcessing = true
        viewModel.messages.append(Message(role: .assistant, content: "partial", messageImages: [], modelName: "gpt-4o"))
        try await settle()
        #expect(try store.list(TomoHistoryQuery()).isEmpty)

        viewModel.messages[1].content = "complete answer"
        viewModel.isProcessing = false
        try await settle()
        let saved = try store.conversation(id: viewModel.conversationID.uuidString)
        #expect(saved.messages.map(\.content) == ["streaming question", "complete answer"])
        #expect(saved.summary.source == .ui)
    }

    @Test func clearingSavesTheEndingConversationAndStartsANewOne() async throws {
        let store = try makeStore()
        let viewModel = ChatViewModel(historyRecorder: ConversationHistoryRecorder(store: store, isEnabled: { true }))
        let firstID = viewModel.conversationID
        viewModel.messages = [
            Message(role: .user, content: "first chat", messageImages: []),
            Message(role: .assistant, content: "cut off", messageImages: []),
        ]
        viewModel.isProcessing = true
        viewModel.clearMessages()
        #expect(viewModel.conversationID != firstID)

        viewModel.isProcessing = false
        viewModel.messages = [Message(role: .user, content: "second chat", messageImages: [])]
        try await settle()

        let first = try store.conversation(id: firstID.uuidString)
        #expect(first.messages.last?.wasTruncated == true)
        #expect(try store.list(TomoHistoryQuery()).map(\.title).sorted() == ["first chat", "second chat"])
    }

    @Test func deletingEveryPairDeletesTheSavedConversation() async throws {
        let store = try makeStore()
        let viewModel = ChatViewModel(historyRecorder: ConversationHistoryRecorder(store: store, isEnabled: { true }))
        viewModel.messages = [
            Message(role: .user, content: "remove me", messageImages: []),
            Message(role: .assistant, content: "ok", messageImages: []),
        ]
        try await settle()
        #expect(try store.list(TomoHistoryQuery()).count == 1)

        viewModel.deleteLastMessagePairImmediately()
        try await settle()
        #expect(try store.list(TomoHistoryQuery()).isEmpty)
    }

    @Test func disabledHistoryWritesNothing() async throws {
        let store = try makeStore()
        let viewModel = ChatViewModel(historyRecorder: ConversationHistoryRecorder(store: store, isEnabled: { false }))
        viewModel.messages = [Message(role: .user, content: "private", messageImages: [])]
        viewModel.saveHistoryNow()
        viewModel.clearMessages()
        try await settle()
        #expect(!FileManager.default.fileExists(atPath: store.url.path))
    }

    @Test func viewModelsWithoutARecorderNeverTouchHistory() async throws {
        let viewModel = ChatViewModel()
        viewModel.messages = [Message(role: .user, content: "preview", messageImages: [])]
        viewModel.saveHistoryNow()
        viewModel.clearMessages()
        #expect(viewModel.messages.isEmpty)
    }
}

// MARK: - Headless runs

private final class SavedRecords: @unchecked Sendable {
    private let lock = NSLock()
    private var records: [HistoryConversationRecord] = []

    var save: @Sendable (HistoryConversationRecord) -> Void {
        { [self] record in lock.withLock { records.append(record) } }
    }

    var count: Int { lock.withLock { records.count } }

    /// Waits for the recorder's background save.
    func first() async -> HistoryConversationRecord {
        while true {
            if let record = lock.withLock({ records.first }) { return record }
            try? await Task.sleep(for: .milliseconds(20))
        }
    }
}

struct HeadlessHistoryRecorderTests {
    private let run = HeadlessHistoryRecorder.Run(
        prompt: TomoPromptInput(text: "Explain WAL mode", attachments: [
            TomoAttachmentInput(name: "a.png", mediaType: "image/png", data: Data([1])),
        ]),
        systemPrompt: "Be brief.",
        model: "gpt-4o",
        personaID: nil,
        personaName: "Tutor",
        startedAt: base
    )

    private func stream(_ responses: [TomoResponse], finish: Bool = true) -> AsyncThrowingStream<TomoResponse, Error> {
        AsyncThrowingStream { continuation in
            responses.forEach { continuation.yield($0) }
            if finish { continuation.finish() }
        }
    }

    @Test func successfulRunIsSavedAndResponsesPassThrough() async throws {
        let id = UUID()
        let responses = [
            TomoResponse(id: id, success: true, outputChunk: "Write-", isFinal: false),
            TomoResponse(id: id, success: true, outputChunk: "ahead", isFinal: false),
            TomoResponse(id: id, success: true, inference: TomoInferenceResult(
                text: "Write-ahead", model: "openai/gpt-4o", provider: "OpenAI", persona: "Tutor",
                durationMilliseconds: 5, inputTokens: nil, outputTokens: nil, thinking: "log first"
            )),
        ]
        let saved = SavedRecords()
        var received: [TomoResponse] = []
        for try await response in HeadlessHistoryRecorder.record(stream(responses), run: run, save: saved.save) {
            received.append(response)
        }
        #expect(received.map(\.outputChunk) == responses.map(\.outputChunk))

        let record = await saved.first()
        #expect(record.source == .headless)
        #expect(record.messages.map(\.role) == ["system", "user", "assistant"])
        #expect(record.messages[0].content == "Be brief.")
        #expect(record.messages[1].content == "Explain WAL mode")
        #expect(record.messages[1].imageCount == 1)
        #expect(record.messages[2].content == "Write-ahead")
        #expect(record.messages[2].thinking == "log first")
        #expect(record.messages[2].model == "gpt-4o")
        #expect(record.messages[2].personaName == "Tutor")
        #expect(!record.messages[2].wasTruncated)
        #expect(record.messages[2].error == nil)
    }

    @Test func providerErrorsAreSavedWithTheError() async throws {
        let saved = SavedRecords()
        let failure = TomoResponse.failure(id: UUID(), error: CompanionError.unavailable("Rate limited"))
        for try await _ in HeadlessHistoryRecorder.record(stream([failure]), run: run, save: saved.save) {}
        let record = await saved.first()
        #expect(record.messages.last?.role == "assistant")
        #expect(record.messages.last?.error == "Rate limited")
    }

    @Test func interruptedRunsAreSavedAsTruncated() async throws {
        let saved = SavedRecords()
        let upstream = stream([TomoResponse(id: UUID(), success: true, outputChunk: "Half an", isFinal: false)], finish: false)
        let consumer = Task {
            for try await _ in HeadlessHistoryRecorder.record(upstream, run: run, save: saved.save) { break }
        }
        _ = try await consumer.value
        let record = await saved.first()
        #expect(record.messages.last?.content == "Half an")
        #expect(record.messages.last?.wasTruncated == true)
        #expect(saved.count == 1)
    }
}

// MARK: - Export formats

struct HistoryExportFormatTests {
    private let utc = TimeZone(identifier: "UTC")!

    private var sample: TomoConversationInfo {
        TomoConversationInfo(
            summary: TomoConversationSummary(
                id: "1a2b3c4d-0000-0000-0000-000000000000", source: .ui, title: "Rate limits & you",
                createdAt: base, updatedAt: base.addingTimeInterval(10), messageCount: 3, models: ["gpt-4o"]
            ),
            messages: [
                TomoHistoryMessage(
                    id: "m1", role: "user", content: "How do I <rate> limit?", timestamp: base, imageCount: 2,
                    capturedTexts: [TomoCapturedText(sourceApp: "Safari", text: "uses ``` fences")]
                ),
                TomoHistoryMessage(
                    id: "m2", role: "assistant", content: "Use a token bucket.", thinking: "Consider leaky bucket.",
                    timestamp: base.addingTimeInterval(5), model: "gpt-4o", personaName: "Reviewer", wasTruncated: true
                ),
                TomoHistoryMessage(
                    id: "m3", role: "assistant", content: "Error: boom", timestamp: base.addingTimeInterval(9), error: "boom"
                ),
            ]
        )
    }

    @Test func markdownMatchesTheChatExportLayout() {
        let markdown = HistoryExportRenderer.markdown(sample, includeThinking: false, timeZone: utc)
        #expect(markdown == """
            # Rate limits & you

            - **Date:** 2026-12-09 10:00
            - **Source:** Tomo app
            - **Model:** gpt-4o
            - **Persona:** Reviewer
            - **Conversation:** 1a2b3c4d-0000-0000-0000-000000000000

            ---

            ### User
            *10:00:00*

            **Captured from Safari:**
            ````
            uses ``` fences
            ````

            How do I <rate> limit?

            *(2 images not saved)*

            ---

            ### Assistant
            *10:00:05*

            Use a token bucket.

            *(truncated)*

            ---

            ### Assistant
            *10:00:09*

            Error: boom

            **Error:** boom

            ---

            """)
        #expect(HistoryExportRenderer.markdown(sample, includeThinking: true, timeZone: utc)
            .contains("<details><summary>Thinking</summary>\n\nConsider leaky bucket.\n\n</details>"))
    }

    @Test func plainTextHasNoMarkup() {
        #expect(HistoryExportRenderer.text(sample, includeThinking: false) == """
            User:
            [Captured from Safari]
            uses ``` fences
            How do I <rate> limit?
            [2 images not saved]

            Assistant:
            Use a token bucket.
            [truncated]

            Assistant:
            Error: boom
            [Error: boom]

            """)
    }

    @Test func jsonKeepsTheFullRecordAndDropsThinkingUnlessAsked() throws {
        let without = try HistoryExportRenderer.json(sample, includeThinking: false)
        let decoded = try JSONDecoder.tomoCompanion.decode(TomoConversationInfo.self, from: Data(without.utf8))
        #expect(decoded.messages.count == 3)
        #expect(decoded.messages[1].thinking == nil)
        #expect(decoded.summary == sample.summary)

        let with = try HistoryExportRenderer.json(sample, includeThinking: true)
        #expect(try JSONDecoder.tomoCompanion.decode(TomoConversationInfo.self, from: Data(with.utf8)) == sample)
    }

    @Test func jsonLinesHaveOneObjectPerMessage() throws {
        let lines = try HistoryExportRenderer.jsonLines(sample).split(separator: "\n")
        #expect(lines.count == 3)
        for line in lines {
            let object = try JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any]
            #expect(object?["conversationID"] as? String == sample.summary.id)
            #expect(object?["conversationTitle"] as? String == "Rate limits & you")
            #expect(object?["thinking"] == nil)
        }
    }

    @MainActor
    @Test func openAIMessagesMatchWhatTomoSends() throws {
        let line = try HistoryExportRenderer.openAI(sample)
        #expect(line.hasSuffix("\n"))
        #expect(!line.dropLast().contains("\n"))
        let object = try #require(JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any])
        let messages = try #require(object["messages"] as? [[String: String]])
        #expect(messages.map { $0["role"] } == ["user", "assistant"]) // the errored reply is left out

        let tomoMessage = Message(
            role: .user, content: "How do I <rate> limit?", messageImages: [],
            texts: [MessageText(text: "uses ``` fences", sourceApp: "Safari")]
        )
        let sent = OpenAIMessageConverter().convertToOpenAIMessages([tomoMessage], systemPrompt: "")
        guard case let .text(expected) = sent[0].content else {
            Issue.record("Expected text content")
            return
        }
        #expect(messages[0]["content"] == expected)
    }

    @Test func fileNamesAreDatedAndSlugged() {
        #expect(HistoryExportRenderer.fileName(for: sample.summary, format: .md, timeZone: utc)
            == "2026-12-09-1a2b3c4d-rate-limits-you.md")
        #expect(HistoryExportRenderer.fileName(for: sample.summary, format: .openai, timeZone: utc).hasSuffix(".jsonl"))
        #expect(HistoryExportRenderer.slug("Café ☕️ notes!!") == "cafe-notes")
        #expect(HistoryExportRenderer.slug("???") == "conversation")
        #expect(HistoryExportRenderer.slug(String(repeating: "word ", count: 20)).count <= 40)
    }
}

struct HistoryExportWriterTests {
    private func directory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("tomo-export-\(UUID().uuidString.prefix(8))", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func info(_ id: String, _ title: String) -> TomoConversationInfo {
        TomoConversationInfo(
            summary: TomoConversationSummary(
                id: id, source: .headless, title: title, createdAt: base, updatedAt: base, messageCount: 1
            ),
            messages: [TomoHistoryMessage(id: "m-\(id)", role: "user", content: title, timestamp: base)]
        )
    }

    @Test func severalConversationsExportAsOneJSONArray() throws {
        let folder = try directory()
        let file = folder.appendingPathComponent("all.json")
        let writer = try HistoryExportWriter(options: HistoryExportOptions(format: .json, destination: .file(file)))
        try writer.write(info("aaaaaaaa", "one"))
        try writer.write(info("bbbbbbbb", "two"))
        #expect(!FileManager.default.fileExists(atPath: file.path)) // only moved into place at the end
        #expect(try writer.finish() == [file])

        let decoded = try JSONDecoder.tomoCompanion.decode([TomoConversationInfo].self, from: Data(contentsOf: file))
        #expect(decoded.map(\.summary.title) == ["one", "two"])
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == ["all.json"])
    }

    @Test func singleConversationExportsAsAnObject() throws {
        let file = try directory().appendingPathComponent("one.json")
        let writer = try HistoryExportWriter(options: HistoryExportOptions(
            format: .json, destination: .file(file), expectsSingleConversation: true
        ))
        try writer.write(info("aaaaaaaa", "one"))
        try writer.finish()
        #expect(try JSONDecoder.tomoCompanion.decode(TomoConversationInfo.self, from: Data(contentsOf: file)).summary.title == "one")
    }

    @Test func existingFilesNeedForce() throws {
        let file = try directory().appendingPathComponent("chat.md")
        try Data("old".utf8).write(to: file)
        #expect(throws: CompanionError.self) {
            try HistoryExportWriter(options: HistoryExportOptions(destination: .file(file)))
        }
        let writer = try HistoryExportWriter(options: HistoryExportOptions(destination: .file(file), force: true))
        try writer.write(info("aaaaaaaa", "new"))
        try writer.finish()
        #expect(try String(contentsOf: file, encoding: .utf8).hasPrefix("# new"))
    }

    @Test func abandonedExportsLeaveNothingBehind() throws {
        let folder = try directory()
        let writer = try HistoryExportWriter(options: HistoryExportOptions(destination: .file(folder.appendingPathComponent("x.md"))))
        try writer.write(info("aaaaaaaa", "partial"))
        writer.abandon()
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty)
    }

    @Test func splitWritesOneFilePerConversation() throws {
        let folder = try directory().appendingPathComponent("chats")
        let options = HistoryExportOptions(format: .txt, destination: .directory(folder))
        let writer = try HistoryExportWriter(options: options, timeZone: TimeZone(identifier: "UTC")!)
        try writer.write(info("aaaaaaaa-1", "First chat"))
        try writer.write(info("bbbbbbbb-2", "Second chat"))
        try writer.finish()
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted() == [
            "2026-12-09-aaaaaaaa-first-chat.txt", "2026-12-09-bbbbbbbb-second-chat.txt",
        ])

        let again = try HistoryExportWriter(options: options, timeZone: TimeZone(identifier: "UTC")!)
        #expect(throws: CompanionError.self) { try again.write(info("aaaaaaaa-1", "First chat")) }
    }

    @Test func standardOutputStreamsJSONLines() throws {
        let file = try directory().appendingPathComponent("stdout")
        FileManager.default.createFile(atPath: file.path, contents: nil)
        let handle = try FileHandle(forWritingTo: file)
        let writer = try HistoryExportWriter(options: HistoryExportOptions(format: .openai), standardOutput: handle)
        try writer.write(info("aaaaaaaa", "one"))
        try writer.write(info("bbbbbbbb", "two"))
        #expect(try writer.finish().isEmpty)
        try handle.close()
        let lines = try String(contentsOf: file, encoding: .utf8).split(separator: "\n")
        #expect(lines == [#"{"messages":[{"content":"one","role":"user"}]}"#, #"{"messages":[{"content":"two","role":"user"}]}"#])
    }

    @Test func terminalOutputMarksTheCurrentConversation() {
        var current = info("aaaaaaaa-1", "Now").summary
        current.isCurrent = true
        let listing = HistoryTerminalOutput.list([current], timeZone: TimeZone(identifier: "UTC")!)
        #expect(listing == "* aaaaaaaa  2026-12-09 10:00  headless    1 msg   Now")
        #expect(HistoryTerminalOutput.list([]) == "No saved conversations match.")
    }
}
