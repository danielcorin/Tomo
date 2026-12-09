import Foundation

enum ConversationHistorySettings {
    static let enabledKey = "tomo.history.enabled"

    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true
    }
}

/// Saves the in-app conversation to the history store as snapshots.
@MainActor
final class ConversationHistoryRecorder {
    let store: ConversationHistoryStore
    private let isEnabled: () -> Bool
    private var savedConversationIDs = Set<UUID>()

    init(
        store: ConversationHistoryStore = .shared,
        isEnabled: @escaping () -> Bool = { ConversationHistorySettings.isEnabled }
    ) {
        self.store = store
        self.isEnabled = isEnabled
    }

    /// Saves `messages` as the conversation's current state. Emptying a conversation that was saved
    /// in this session deletes it. `synchronously` is for app termination and reads that must see it.
    func record(
        conversationID: UUID,
        messages: [Message],
        streamWasInterrupted: Bool = false,
        synchronously: Bool = false
    ) {
        guard isEnabled() else { return }
        if messages.isEmpty, !savedConversationIDs.contains(conversationID) { return }

        var records = messages.map(Self.record)
        if streamWasInterrupted, let last = records.indices.last, records[last].role == "assistant" {
            records[last].wasTruncated = true
        }
        let snapshot = HistoryConversationRecord(id: conversationID, source: .ui, messages: records)
        if records.isEmpty {
            savedConversationIDs.remove(conversationID)
        } else {
            savedConversationIDs.insert(conversationID)
        }
        if synchronously {
            try? store.save(snapshot)
        } else {
            store.saveInBackground(snapshot)
        }
    }

    private static func record(_ message: Message) -> HistoryMessageRecord {
        let role: String
        switch message.role {
        case .user: role = "user"
        case .assistant: role = "assistant"
        case .system: role = "system"
        }
        return HistoryMessageRecord(
            id: message.id,
            role: role,
            content: message.content,
            thinking: message.thinking,
            timestamp: message.timestamp,
            model: message.modelName.isEmpty ? nil : message.modelName,
            personaID: message.personaId,
            personaName: message.personaId.flatMap { id in
                PersonaManager.shared.personas.first { $0.id == id }?.name
            },
            wasTruncated: message.wasTruncated,
            error: message.error,
            imageCount: message.images.count,
            capturedTexts: message.texts.map {
                TomoCapturedText(sourceApp: $0.sourceApp, text: $0.text)
            }
        )
    }
}

/// Saves a headless `tomo PROMPT` run as a one-turn conversation once its response stream ends,
/// passing every response through unchanged.
enum HeadlessHistoryRecorder {
    struct Run: Sendable {
        var prompt: TomoPromptInput
        var systemPrompt: String
        var model: String
        var personaID: UUID?
        var personaName: String?
        var startedAt = Date()
    }

    static func record(
        _ upstream: AsyncThrowingStream<TomoResponse, Error>,
        run: Run,
        save: @escaping @Sendable (HistoryConversationRecord) -> Void
    ) -> AsyncThrowingStream<TomoResponse, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                var text = ""
                var thinking = ""
                var finalText: String?
                var finalThinking: String?
                var error: String?
                var completed = false
                do {
                    for try await response in upstream {
                        if !response.success {
                            error = response.message ?? "The request failed."
                        }
                        text += response.outputChunk ?? ""
                        thinking += response.thinkingChunk ?? ""
                        if let inference = response.inference {
                            finalText = inference.text
                            finalThinking = inference.thinking
                        }
                        if response.isFinal { completed = true }
                        continuation.yield(response)
                    }
                    continuation.finish()
                } catch let thrown {
                    error = thrown.localizedDescription
                    completed = true
                    continuation.finish(throwing: thrown)
                }
                save(conversation(
                    run: run,
                    text: finalText ?? text,
                    thinking: finalThinking ?? thinking,
                    error: error,
                    interrupted: !completed
                ))
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    static func conversation(
        run: Run,
        text: String,
        thinking: String,
        error: String?,
        interrupted: Bool,
        finishedAt: Date = Date()
    ) -> HistoryConversationRecord {
        var messages: [HistoryMessageRecord] = []
        let systemPrompt = run.systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if !systemPrompt.isEmpty {
            messages.append(HistoryMessageRecord(
                id: UUID(), role: "system", content: systemPrompt, timestamp: run.startedAt
            ))
        }
        messages.append(HistoryMessageRecord(
            id: UUID(),
            role: "user",
            content: run.prompt.text,
            timestamp: run.startedAt,
            imageCount: run.prompt.attachments.count
        ))
        if !text.isEmpty || !thinking.isEmpty || error != nil {
            messages.append(HistoryMessageRecord(
                id: UUID(),
                role: "assistant",
                content: text,
                thinking: thinking,
                timestamp: finishedAt,
                model: run.model,
                personaID: run.personaID,
                personaName: run.personaName,
                wasTruncated: interrupted,
                error: error
            ))
        }
        return HistoryConversationRecord(id: UUID(), source: .headless, messages: messages)
    }
}
