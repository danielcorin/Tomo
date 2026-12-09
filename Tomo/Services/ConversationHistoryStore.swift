import Foundation
import OSLog
import SQLite3

struct HistoryMessageRecord: Equatable, Sendable {
    var id: UUID
    var role: String
    var content: String
    var thinking: String = ""
    var timestamp: Date
    var model: String?
    var personaID: UUID?
    var personaName: String?
    var wasTruncated = false
    var error: String?
    var imageCount = 0
    var capturedTexts: [TomoCapturedText] = []
}

struct HistoryConversationRecord: Equatable, Sendable {
    var id: UUID
    var source: TomoHistorySource
    var messages: [HistoryMessageRecord]
}

/// Builds FTS5 match expressions from what people type, so punctuation never reaches FTS5 as syntax.
enum HistorySearchSyntax {
    static func matchExpression(_ text: String, raw: Bool, includeThinking: Bool) throws -> String {
        let body = raw
            ? text.trimmingCharacters(in: .whitespacesAndNewlines)
            : terms(in: text).joined(separator: " ")
        guard !body.isEmpty else {
            throw CompanionError.invalidArgument("The search query has no words to match.")
        }
        return includeThinking ? "(\(body))" : "{content attachments} : (\(body))"
    }

    /// Words must all match; `"quoted phrases"` match as phrases; a trailing `*` matches a prefix.
    static func terms(in text: String) -> [String] {
        var terms: [String] = []
        var index = text.startIndex
        while index < text.endIndex {
            let character = text[index]
            if character.isWhitespace {
                index = text.index(after: index)
            } else if character == "\"" {
                let start = text.index(after: index)
                let end = text[start...].firstIndex(of: "\"") ?? text.endIndex
                let phrase = String(text[start ..< end])
                if hasSearchableCharacters(phrase) { terms.append(quoted(phrase)) }
                index = end < text.endIndex ? text.index(after: end) : end
            } else {
                let end = text[index...].firstIndex(where: \.isWhitespace) ?? text.endIndex
                let word = String(text[index ..< end])
                let isPrefix = word.hasSuffix("*")
                let core = isPrefix ? String(word.reversed().drop(while: { $0 == "*" }).reversed()) : word
                if hasSearchableCharacters(core) { terms.append(quoted(core) + (isPrefix ? "*" : "")) }
                index = end
            }
        }
        return terms
    }

    private static func quoted(_ value: String) -> String {
        "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    private static func hasSearchableCharacters(_ value: String) -> Bool {
        value.contains { $0.isLetter || $0.isNumber }
    }
}

/// Conversation history in one SQLite file. Every call runs on a private serial queue; the
/// database opens on first use, so nothing is created until a conversation is saved or read.
final class ConversationHistoryStore: @unchecked Sendable {
    static let shared = ConversationHistoryStore(url: TomoCompanionPaths.historyDatabaseURL)
    static let schemaVersion: Int32 = 1
    static let defaultLimit = 20

    let url: URL
    private let queue = DispatchQueue(label: "llc.wvlen.Tomo.conversation-history")
    private var database: OpaquePointer?
    private static let logger = Logger(subsystem: AppConfig.loggingSubsystem, category: "ConversationHistory")

    init(url: URL) {
        self.url = url
    }

    deinit {
        if let database { sqlite3_close(database) }
    }

    // MARK: Writes

    /// Replaces the saved copy of a conversation with this snapshot. An empty snapshot deletes it.
    func save(_ record: HistoryConversationRecord, now: Date = Date()) throws {
        try queue.sync { try saveOnQueue(record, now: now) }
    }

    func saveInBackground(_ record: HistoryConversationRecord, now: Date = Date()) {
        queue.async {
            do {
                try self.saveOnQueue(record, now: now)
            } catch {
                Self.logger.error("Could not save conversation history: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    @discardableResult
    func deleteConversations(_ identifiers: [String]) throws -> Int {
        try queue.sync {
            let database = try openIfNeeded()
            return try transaction(database) {
                var deleted = 0
                for identifier in identifiers {
                    let statement = try Statement(database, "DELETE FROM conversations WHERE id = ?")
                    try statement.bind([.text(identifier.lowercased())])
                    try statement.run()
                    deleted += Int(sqlite3_changes(database))
                }
                return deleted
            }
        }
    }

    // MARK: Reads

    /// Resolves `last`, a full ID, or a unique prefix of at least six characters.
    func resolveIdentifier(_ token: String) throws -> String {
        try queue.sync { try resolveOnQueue(token) }
    }

    func list(_ query: TomoHistoryQuery) throws -> [TomoConversationSummary] {
        try queue.sync {
            let database = try openIfNeeded()
            let filters = conversationFilters(query)
            let statement = try Statement(database, """
                SELECT \(Self.summaryColumns) FROM conversations c
                \(filters.whereClause)
                ORDER BY c.updated_at DESC
                LIMIT ?
                """)
            try statement.bind(filters.bindings + [.int(query.limit ?? Self.defaultLimit)])
            return try statement.rows().map(Self.summary)
        }
    }

    func conversation(id: String) throws -> TomoConversationInfo {
        try queue.sync {
            let database = try openIfNeeded()
            let summaryStatement = try Statement(
                database,
                "SELECT \(Self.summaryColumns) FROM conversations c WHERE c.id = ?"
            )
            try summaryStatement.bind([.text(id.lowercased())])
            guard let row = try summaryStatement.rows().first else {
                throw CompanionError.notFound("No conversation matches '\(id)'.")
            }
            let messages = try Statement(database, """
                SELECT id, role, content, thinking, timestamp, model, persona_id, persona_name,
                       was_truncated, error, image_count, attachments_json
                FROM messages WHERE conversation_id = ? ORDER BY ordinal
                """)
            try messages.bind([.text(id.lowercased())])
            let decoder = JSONDecoder()
            let messageInfos = try messages.rows().map { row in
                TomoHistoryMessage(
                    id: row.text(0),
                    role: row.text(1),
                    content: row.text(2),
                    thinking: row.text(3).isEmpty ? nil : row.text(3),
                    timestamp: Date(timeIntervalSince1970: row.double(4)),
                    model: row.optionalText(5),
                    personaID: row.optionalText(6),
                    personaName: row.optionalText(7),
                    wasTruncated: row.int(8) != 0,
                    error: row.optionalText(9),
                    imageCount: row.int(10),
                    capturedTexts: (try? decoder.decode(
                        [TomoCapturedText].self,
                        from: Data(row.text(11).utf8)
                    )) ?? []
                )
            }
            return TomoConversationInfo(summary: Self.summary(row), messages: messageInfos)
        }
    }

    /// Message-level matches, best first. With `groupByConversation`, one row per conversation.
    func search(_ query: TomoHistoryQuery) throws -> [TomoHistoryMatch] {
        try queue.sync {
            let database = try openIfNeeded()
            let expression = try HistorySearchSyntax.matchExpression(
                query.text ?? "",
                raw: query.raw,
                includeThinking: query.includeThinking
            )
            let filters = messageFilters(query)
            let limit = query.limit ?? Self.defaultLimit
            let statement = try Statement(database, """
                SELECT m.id, m.conversation_id, c.title, c.source, m.role, m.timestamp, m.model,
                       snippet(messages_fts, -1, ?, ?, '…', 16)
                FROM messages_fts
                JOIN messages m ON m.seq = messages_fts.rowid
                JOIN conversations c ON c.id = m.conversation_id
                WHERE messages_fts MATCH ?\(filters.andClause)
                ORDER BY bm25(messages_fts), m.timestamp DESC
                LIMIT ?
                """)
            try statement.bind(
                [
                    .text(TomoHistoryMatch.highlightStart),
                    .text(TomoHistoryMatch.highlightEnd),
                    .text(expression),
                ] + filters.bindings + [.int(query.groupByConversation ? -1 : limit)]
            )
            let rows: [Row]
            do {
                rows = try statement.rows()
            } catch let error as CompanionError where query.raw {
                throw CompanionError.invalidArgument("Invalid search syntax: \(error.localizedDescription)")
            }
            let matches = rows.map { row in
                TomoHistoryMatch(
                    conversationID: row.text(1),
                    conversationTitle: row.text(2),
                    source: TomoHistorySource(rawValue: row.text(3)) ?? .ui,
                    messageID: row.text(0),
                    role: row.text(4),
                    timestamp: Date(timeIntervalSince1970: row.double(5)),
                    model: row.optionalText(6),
                    excerpt: row.text(7)
                )
            }
            guard query.groupByConversation else { return matches }

            var grouped: [TomoHistoryMatch] = []
            var positions: [String: Int] = [:]
            for match in matches {
                if let position = positions[match.conversationID] {
                    grouped[position].matchCount += 1
                } else {
                    positions[match.conversationID] = grouped.count
                    grouped.append(match)
                }
            }
            return Array(grouped.prefix(limit))
        }
    }

    /// Conversation IDs selected for export, oldest first; explicit IDs keep their order.
    func exportIdentifiers(_ query: TomoHistoryQuery) throws -> [String] {
        try queue.sync {
            if !query.identifiers.isEmpty {
                var seen = Set<String>()
                return try query.identifiers
                    .map { try resolveOnQueue($0) }
                    .filter { seen.insert($0).inserted }
            }
            let database = try openIfNeeded()
            var filters = conversationFilters(query)
            if let text = query.text {
                let expression = try HistorySearchSyntax.matchExpression(
                    text,
                    raw: query.raw,
                    includeThinking: query.includeThinking
                )
                var clause = """
                    c.id IN (SELECT m.conversation_id FROM messages_fts
                    JOIN messages m ON m.seq = messages_fts.rowid WHERE messages_fts MATCH ?
                    """
                var bindings: [Binding] = [.text(expression)]
                if let role = query.role {
                    clause += " AND m.role = ?"
                    bindings.append(.text(role))
                }
                filters.clauses.insert(clause + ")", at: 0)
                filters.bindings.insert(contentsOf: bindings, at: 0)
            }
            let statement = try Statement(database, """
                SELECT c.id FROM conversations c
                \(filters.whereClause)
                ORDER BY c.created_at
                LIMIT ?
                """)
            try statement.bind(filters.bindings + [.int(query.limit ?? -1)])
            return try statement.rows().map { $0.text(0) }
        }
    }

    // MARK: Queue-only implementation

    private func saveOnQueue(_ record: HistoryConversationRecord, now: Date) throws {
        let database = try openIfNeeded()
        let id = record.id.uuidString.lowercased()
        try transaction(database) {
            guard !record.messages.isEmpty else {
                let delete = try Statement(database, "DELETE FROM conversations WHERE id = ?")
                try delete.bind([.text(id)])
                try delete.run()
                return
            }
            let upsert = try Statement(database, """
                INSERT INTO conversations (id, source, title, created_at, updated_at, message_count)
                VALUES (?, ?, ?, ?, ?, ?)
                ON CONFLICT(id) DO UPDATE SET
                    title = excluded.title,
                    updated_at = excluded.updated_at,
                    message_count = excluded.message_count
                """)
            try upsert.bind([
                .text(id),
                .text(record.source.rawValue),
                .text(Self.title(for: record.messages)),
                .double((record.messages.first?.timestamp ?? now).timeIntervalSince1970),
                .double(now.timeIntervalSince1970),
                .int(record.messages.count),
            ])
            try upsert.run()

            let clear = try Statement(database, "DELETE FROM messages WHERE conversation_id = ?")
            try clear.bind([.text(id)])
            try clear.run()

            let encoder = JSONEncoder()
            let insert = try Statement(database, """
                INSERT INTO messages (id, conversation_id, ordinal, role, content, thinking, attachments,
                    attachments_json, timestamp, model, persona_id, persona_name, was_truncated, error, image_count)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """)
            for (ordinal, message) in record.messages.enumerated() {
                let attachmentsJSON = String(
                    decoding: try encoder.encode(message.capturedTexts),
                    as: UTF8.self
                )
                try insert.reset()
                try insert.bind([
                    .text(message.id.uuidString.lowercased()),
                    .text(id),
                    .int(ordinal),
                    .text(message.role),
                    .text(message.content),
                    .text(message.thinking),
                    .text(message.capturedTexts.map(\.text).joined(separator: "\n\n")),
                    .text(attachmentsJSON),
                    .double(message.timestamp.timeIntervalSince1970),
                    message.model.map { .text($0) } ?? .null,
                    message.personaID.map { .text($0.uuidString.lowercased()) } ?? .null,
                    message.personaName.map { .text($0) } ?? .null,
                    .int(message.wasTruncated ? 1 : 0),
                    message.error.map { .text($0) } ?? .null,
                    .int(message.imageCount),
                ])
                try insert.run()
            }
        }
    }

    private func resolveOnQueue(_ token: String) throws -> String {
        let database = try openIfNeeded()
        let value = token.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if value == "last" {
            let statement = try Statement(
                database,
                "SELECT id FROM conversations ORDER BY updated_at DESC LIMIT 1"
            )
            guard let row = try statement.rows().first else {
                throw CompanionError.notFound("No conversations are saved yet.")
            }
            return row.text(0)
        }
        guard !value.isEmpty, value.allSatisfy({ $0.isHexDigit || $0 == "-" }) else {
            throw CompanionError.invalidArgument("'\(token)' is not a conversation ID.")
        }
        guard value.count >= 6 else {
            throw CompanionError.invalidArgument(
                "Use at least 6 characters of a conversation ID ('\(token)' is too short)."
            )
        }
        let statement = try Statement(
            database,
            "SELECT id FROM conversations WHERE substr(id, 1, ?) = ? LIMIT 2"
        )
        try statement.bind([.int(value.count), .text(value)])
        let rows = try statement.rows()
        guard let first = rows.first else {
            throw CompanionError.notFound("No conversation matches '\(token)'.")
        }
        guard rows.count == 1 else {
            throw CompanionError.invalidArgument(
                "'\(token)' matches more than one conversation. Use more characters."
            )
        }
        return first.text(0)
    }

    private struct Filters {
        var clauses: [String] = []
        var bindings: [Binding] = []

        var whereClause: String {
            clauses.isEmpty ? "" : "WHERE " + clauses.joined(separator: " AND ")
        }

        var andClause: String {
            clauses.isEmpty ? "" : " AND " + clauses.joined(separator: " AND ")
        }
    }

    private static let modelFilter = """
        EXISTS (SELECT 1 FROM messages fm WHERE fm.conversation_id = c.id
            AND instr(lower(fm.model), lower(?)) > 0)
        """

    /// Conversation-level filters: `since` matches recent activity, `until` matches when it began.
    private func conversationFilters(_ query: TomoHistoryQuery) -> Filters {
        var filters = Filters()
        if let since = query.since {
            filters.clauses.append("c.updated_at >= ?")
            filters.bindings.append(.double(since.timeIntervalSince1970))
        }
        if let until = query.until {
            filters.clauses.append("c.created_at <= ?")
            filters.bindings.append(.double(until.timeIntervalSince1970))
        }
        if let source = query.source {
            filters.clauses.append("c.source = ?")
            filters.bindings.append(.text(source.rawValue))
        }
        if let model = query.model {
            filters.clauses.append(Self.modelFilter)
            filters.bindings.append(.text(model))
        }
        return filters
    }

    /// Search filters: dates and role apply to the matching message, source and model to its conversation.
    private func messageFilters(_ query: TomoHistoryQuery) -> Filters {
        var filters = Filters()
        if let since = query.since {
            filters.clauses.append("m.timestamp >= ?")
            filters.bindings.append(.double(since.timeIntervalSince1970))
        }
        if let until = query.until {
            filters.clauses.append("m.timestamp <= ?")
            filters.bindings.append(.double(until.timeIntervalSince1970))
        }
        if let role = query.role {
            filters.clauses.append("m.role = ?")
            filters.bindings.append(.text(role))
        }
        if let source = query.source {
            filters.clauses.append("c.source = ?")
            filters.bindings.append(.text(source.rawValue))
        }
        if let model = query.model {
            filters.clauses.append(Self.modelFilter)
            filters.bindings.append(.text(model))
        }
        return filters
    }

    private static let summaryColumns = """
        c.id, c.source, c.title, c.created_at, c.updated_at, c.message_count,
        (SELECT group_concat(model, char(31)) FROM (
            SELECT model FROM messages WHERE conversation_id = c.id AND model IS NOT NULL AND model <> ''
            GROUP BY model ORDER BY min(ordinal)))
        """

    private static func summary(_ row: Row) -> TomoConversationSummary {
        TomoConversationSummary(
            id: row.text(0),
            source: TomoHistorySource(rawValue: row.text(1)) ?? .ui,
            title: row.text(2),
            createdAt: Date(timeIntervalSince1970: row.double(3)),
            updatedAt: Date(timeIntervalSince1970: row.double(4)),
            messageCount: row.int(5),
            models: row.optionalText(6)?.split(separator: "\u{1F}").map(String.init) ?? []
        )
    }

    static func title(for messages: [HistoryMessageRecord]) -> String {
        let user = messages.filter { $0.role == "user" }
        let candidates = user.map(\.content) + user.flatMap { $0.capturedTexts.map(\.text) }
            + messages.map(\.content)
        let source = candidates.first {
            !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        } ?? (user.contains { $0.imageCount > 0 } ? "Image" : "Untitled")
        let collapsed = source.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return collapsed.count > 80 ? String(collapsed.prefix(79)) + "…" : collapsed
    }

    // MARK: SQLite

    private func openIfNeeded() throws -> OpaquePointer {
        if let database { return database }
        let fileManager = FileManager.default
        let directory = url.deletingLastPathComponent()
        if !fileManager.fileExists(atPath: directory.path) {
            try fileManager.createDirectory(
                at: directory,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
        }
        var handle: OpaquePointer?
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_NOMUTEX
        guard sqlite3_open_v2(url.path, &handle, flags, nil) == SQLITE_OK, let handle else {
            let message = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "unknown error"
            if let handle { sqlite3_close(handle) }
            throw CompanionError.unavailable("Could not open conversation history: \(message)")
        }
        do {
            chmod(url.path, 0o600)
            try execute(handle, "PRAGMA foreign_keys = ON")
            try execute(handle, "PRAGMA busy_timeout = 2000")
            try execute(handle, "PRAGMA journal_mode = WAL")
            try migrate(handle)
        } catch {
            sqlite3_close(handle)
            throw error
        }
        database = handle
        return handle
    }

    private func migrate(_ database: OpaquePointer) throws {
        let version = try Statement(database, "PRAGMA user_version").rows().first?.int(0) ?? 0
        if version > Int(Self.schemaVersion) {
            throw CompanionError.unavailable(
                "Conversation history was written by a newer version of Tomo. Update Tomo to read it."
            )
        }
        guard version < Int(Self.schemaVersion) else { return }
        try transaction(database) {
            try execute(database, """
                CREATE TABLE conversations (
                    id TEXT PRIMARY KEY,
                    source TEXT NOT NULL CHECK (source IN ('ui', 'headless')),
                    title TEXT NOT NULL,
                    created_at REAL NOT NULL,
                    updated_at REAL NOT NULL,
                    message_count INTEGER NOT NULL
                );
                CREATE INDEX conversations_updated_at ON conversations (updated_at);
                CREATE INDEX conversations_created_at ON conversations (created_at);
                CREATE TABLE messages (
                    seq INTEGER PRIMARY KEY,
                    id TEXT NOT NULL,
                    conversation_id TEXT NOT NULL REFERENCES conversations (id) ON DELETE CASCADE,
                    ordinal INTEGER NOT NULL,
                    role TEXT NOT NULL,
                    content TEXT NOT NULL,
                    thinking TEXT NOT NULL DEFAULT '',
                    attachments TEXT NOT NULL DEFAULT '',
                    attachments_json TEXT NOT NULL DEFAULT '[]',
                    timestamp REAL NOT NULL,
                    model TEXT,
                    persona_id TEXT,
                    persona_name TEXT,
                    was_truncated INTEGER NOT NULL DEFAULT 0,
                    error TEXT,
                    image_count INTEGER NOT NULL DEFAULT 0,
                    UNIQUE (conversation_id, id)
                );
                CREATE INDEX messages_conversation ON messages (conversation_id, ordinal);
                CREATE VIRTUAL TABLE messages_fts USING fts5 (
                    content, attachments, thinking,
                    content = 'messages', content_rowid = 'seq',
                    tokenize = 'porter unicode61 remove_diacritics 2'
                );
                CREATE TRIGGER messages_fts_insert AFTER INSERT ON messages BEGIN
                    INSERT INTO messages_fts (rowid, content, attachments, thinking)
                    VALUES (new.seq, new.content, new.attachments, new.thinking);
                END;
                CREATE TRIGGER messages_fts_delete AFTER DELETE ON messages BEGIN
                    INSERT INTO messages_fts (messages_fts, rowid, content, attachments, thinking)
                    VALUES ('delete', old.seq, old.content, old.attachments, old.thinking);
                END;
                CREATE TRIGGER messages_fts_update AFTER UPDATE ON messages BEGIN
                    INSERT INTO messages_fts (messages_fts, rowid, content, attachments, thinking)
                    VALUES ('delete', old.seq, old.content, old.attachments, old.thinking);
                    INSERT INTO messages_fts (rowid, content, attachments, thinking)
                    VALUES (new.seq, new.content, new.attachments, new.thinking);
                END;
                PRAGMA user_version = \(Self.schemaVersion);
                """)
        }
    }

    private func transaction<T>(_ database: OpaquePointer, _ body: () throws -> T) throws -> T {
        try execute(database, "BEGIN IMMEDIATE")
        do {
            let result = try body()
            try execute(database, "COMMIT")
            return result
        } catch {
            try? execute(database, "ROLLBACK")
            throw error
        }
    }

    private func execute(_ database: OpaquePointer, _ sql: String) throws {
        var message: UnsafeMutablePointer<CChar>?
        guard sqlite3_exec(database, sql, nil, nil, &message) == SQLITE_OK else {
            let text = message.map { String(cString: $0) } ?? "unknown error"
            sqlite3_free(message)
            throw CompanionError.unavailable("Conversation history error: \(text)")
        }
    }
}

// MARK: - Minimal statement wrapper

private enum Binding {
    case text(String)
    case int(Int)
    case double(Double)
    case null
}

private struct Row {
    let values: [Any?]

    func text(_ index: Int) -> String { values[index] as? String ?? "" }
    func optionalText(_ index: Int) -> String? { values[index] as? String }
    func int(_ index: Int) -> Int { values[index] as? Int ?? 0 }
    func double(_ index: Int) -> Double {
        if let value = values[index] as? Double { return value }
        return Double(values[index] as? Int ?? 0)
    }
}

private final class Statement {
    private let database: OpaquePointer
    private var handle: OpaquePointer?
    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    init(_ database: OpaquePointer, _ sql: String) throws {
        self.database = database
        guard sqlite3_prepare_v2(database, sql, -1, &handle, nil) == SQLITE_OK else {
            throw CompanionError.unavailable(
                "Conversation history error: \(String(cString: sqlite3_errmsg(database)))"
            )
        }
    }

    deinit {
        sqlite3_finalize(handle)
    }

    func bind(_ bindings: [Binding]) throws {
        for (offset, binding) in bindings.enumerated() {
            let index = Int32(offset + 1)
            let result: Int32
            switch binding {
            case .text(let value): result = sqlite3_bind_text(handle, index, value, -1, Self.transient)
            case .int(let value): result = sqlite3_bind_int64(handle, index, Int64(value))
            case .double(let value): result = sqlite3_bind_double(handle, index, value)
            case .null: result = sqlite3_bind_null(handle, index)
            }
            guard result == SQLITE_OK else { throw error() }
        }
    }

    func reset() throws {
        sqlite3_reset(handle)
        sqlite3_clear_bindings(handle)
    }

    func run() throws {
        let result = sqlite3_step(handle)
        guard result == SQLITE_DONE || result == SQLITE_ROW else { throw error() }
    }

    func rows() throws -> [Row] {
        var rows: [Row] = []
        while true {
            let result = sqlite3_step(handle)
            if result == SQLITE_DONE { return rows }
            guard result == SQLITE_ROW else { throw error() }
            let count = sqlite3_column_count(handle)
            rows.append(Row(values: (0 ..< count).map { column -> Any? in
                switch sqlite3_column_type(handle, column) {
                case SQLITE_INTEGER: return Int(sqlite3_column_int64(handle, column))
                case SQLITE_FLOAT: return sqlite3_column_double(handle, column)
                case SQLITE_NULL: return nil
                default:
                    guard let text = sqlite3_column_text(handle, column) else { return nil }
                    return String(cString: text)
                }
            }))
        }
    }

    private func error() -> CompanionError {
        .unavailable("Conversation history error: \(String(cString: sqlite3_errmsg(database)))")
    }
}
