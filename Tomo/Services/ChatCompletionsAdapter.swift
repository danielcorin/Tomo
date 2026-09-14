import Foundation
import SwiftOpenAI

/// Request and response conventions shared by Chat Completions-compatible endpoints.
/// Reading an optional thinking field never opts a provider into extra reasoning.
enum ChatCompletionsAdapter {
    static func makeRequest(
        parameters: ChatCompletionParameters, baseURL: String, apiKey: String, stream: Bool
    ) throws -> URLRequest {
        var body = try JSONSerialization.jsonObject(with: JSONEncoder().encode(parameters)) as? [String: Any] ?? [:]
        body["stream"] = stream
        return try makeRequest(body: body, baseURL: baseURL, apiKey: apiKey)
    }

    static func makeRequest(body: [String: Any], baseURL: String, apiKey: String) throws -> URLRequest {
        var request = URLRequest(url: try LocalAPIEndpointBuilder.chatCompletionsURL(baseURL: baseURL))
        request.httpMethod = "POST"
        request.timeoutInterval = 600
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(body["stream"] as? Bool == true ? "text/event-stream" : "application/json", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
        request.setValue("Tomo", forHTTPHeaderField: "X-Title")
        return request
    }

    static func completionObject(_ data: Data) throws -> [String: Any] {
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw CompanionError.protocolFailure("The provider returned invalid JSON.")
        }
        return try completionObject(object)
    }

    static func completionObject(_ object: [String: Any]) throws -> [String: Any] {
        if let error = object["error"] as? [String: Any] {
            throw CompanionError.unavailable(error["message"] as? String ?? "The provider returned an error.")
        }
        guard let choices = object["choices"] as? [[String: Any]], !choices.isEmpty else {
            throw CompanionError.protocolFailure("The provider returned a completion without choices.")
        }
        return normalized(object, key: "message")
    }

    /// A server may return a complete JSON message even when streaming was requested.
    static func completionChunk(_ object: [String: Any]) throws -> ChatCompletionChunkObject {
        var result = object
        result["choices"] = (object["choices"] as? [[String: Any]] ?? []).map { choice in
            var choice = choice
            choice["delta"] = choice.removeValue(forKey: "message")
            return choice
        }
        return try JSONDecoder().decode(ChatCompletionChunkObject.self, from: JSONSerialization.data(withJSONObject: result))
    }

    static func normalized(_ object: [String: Any], key: String) -> [String: Any] {
        var result = object
        guard var choices = result["choices"] as? [[String: Any]] else { return result }
        for index in choices.indices {
            guard var container = choices[index][key] as? [String: Any] else { continue }
            // Compatible endpoints can send duplicate representations. Prefer the direct fields.
            let text: String
            if let reasoning = visibleText(container["reasoning"]), !reasoning.isEmpty {
                text = reasoning
            } else if let reasoning = visibleText(container["reasoning_content"]), !reasoning.isEmpty {
                text = reasoning
            } else {
                text = (container["reasoning_details"] as? [[String: Any]] ?? []).compactMap { detail -> String? in
                    switch detail["type"] as? String {
                    case "reasoning.summary": return detail["summary"] as? String
                    case "reasoning.text": return detail["text"] as? String
                    default: return nil // Encrypted payloads and signatures are never display text.
                    }
                }.joined()
            }
            if !text.isEmpty || container["reasoning_content"] is [[String: Any]] {
                container["reasoning_content"] = text
            }
            if container["content"] is [[String: Any]] {
                container["content"] = visibleText(container["content"]) ?? ""
            }
            choices[index][key] = container
        }
        result["choices"] = choices
        return result
    }

    private static func visibleText(_ value: Any?) -> String? {
        if let text = value as? String { return text }
        guard let parts = value as? [[String: Any]] else { return nil }
        return parts.compactMap { part -> String? in
            if let type = part["type"] as? String, !["text", "output_text", "summary_text"].contains(type) { return nil }
            return part["text"] as? String
        }.joined()
    }
}
