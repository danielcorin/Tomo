import Foundation

/// SSE framing is shared by all providers; JSON event schemas are handled separately.
struct ServerSentEventDecoder {
    private var line = Data()
    private var dataLines: [String] = []
    private var eventBytes = 0
    private var previousWasCR = false
    private let limit = 32 * 1_024 * 1_024

    mutating func append(_ byte: UInt8) throws -> String? {
        if previousWasCR {
            previousWasCR = false
            if byte == 10 { return nil }
        }
        if byte == 10 || byte == 13 {
            previousWasCR = byte == 13
            return try finishLine()
        }
        guard line.count + eventBytes < limit else {
            throw CompanionError.protocolFailure("The provider's streaming event exceeded 32 MB.")
        }
        line.append(byte)
        return nil
    }

    private mutating func finishLine() throws -> String? {
        guard let text = String(data: line, encoding: .utf8) else {
            throw CompanionError.protocolFailure("The provider returned invalid UTF-8 in its stream.")
        }
        line.removeAll(keepingCapacity: true)
        if text.isEmpty {
            defer { dataLines.removeAll(keepingCapacity: true); eventBytes = 0 }
            return dataLines.isEmpty ? nil : dataLines.joined(separator: "\n")
        }
        // Comments, event names, IDs, and reconnect hints are not JSON payloads.
        let separator = text.firstIndex(of: ":") ?? text.endIndex
        guard text[..<separator] == "data" else { return nil }
        var value = separator == text.endIndex ? Substring() : text[text.index(after: separator)...]
        if value.first == " " { value = value.dropFirst() }
        dataLines.append(String(value))
        eventBytes += value.utf8.count + 1
        return nil
    }
}
