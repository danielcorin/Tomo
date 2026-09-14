import Foundation

struct LocalAPIProviderConfiguration: Sendable {
    let providerName: String
    let upstreamModel: String
    let apiKey: String
    let chatCompletionsURL: URL
}

enum LocalAPIConfigurationError: LocalizedError, Equatable {
    case invalidModelIdentifier
    case providerNotFound(String)
    case modelNotConfigured(provider: String, model: String)
    case missingAPIKey(String)
    case invalidBaseURL(String)

    var errorDescription: String? {
        switch self {
        case .invalidModelIdentifier:
            return "Model must use the <provider>/<model> format."
        case let .providerNotFound(provider):
            return "Provider '\(provider)' is not configured in Tomo."
        case let .modelNotConfigured(provider, model):
            return "Model '\(model)' is not configured for provider '\(provider)' in Tomo."
        case let .missingAPIKey(provider):
            return "Provider '\(provider)' does not have an API key configured in Tomo."
        case let .invalidBaseURL(baseURL):
            return "Provider base URL '\(baseURL)' is invalid."
        }
    }
}

enum LocalAPIRequestValidationError: LocalizedError, Equatable {
    case invalidJSON
    case missingModel
    case missingMessages

    var errorDescription: String? {
        switch self {
        case .invalidJSON:
            return "Request body must be a JSON object."
        case .missingModel:
            return "Request body must include a non-empty model."
        case .missingMessages:
            return "Request body must include a messages array."
        }
    }
}

enum LocalAPIModelIdentifier {
    static func make(provider: String, model: String) -> String {
        "\(providerIdentifier(for: provider))/\(model)"
    }

    static func providerIdentifier(for provider: String) -> String {
        let normalized = provider
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let components = normalized.split { character in
            !character.isLetter && !character.isNumber
        }

        return components.isEmpty
            ? "provider"
            : components.map(String.init).joined(separator: "-")
    }

    static func parse(_ identifier: String) throws -> (provider: String, model: String) {
        guard let separator = identifier.firstIndex(of: "/") else {
            throw LocalAPIConfigurationError.invalidModelIdentifier
        }

        let provider = String(identifier[..<separator])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let modelStart = identifier.index(after: separator)
        let model = String(identifier[modelStart...])
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !provider.isEmpty, !model.isEmpty else {
            throw LocalAPIConfigurationError.invalidModelIdentifier
        }

        return (provider, model)
    }
}

enum LocalAPIEndpointBuilder {
    static func chatCompletionsURL(baseURL: String) throws -> URL {
        let trimmed = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasScheme = trimmed.range(
            of: "^[a-zA-Z][a-zA-Z0-9+.-]*://",
            options: .regularExpression
        ) != nil
        let candidate = hasScheme ? trimmed : "https://\(trimmed)"

        guard var components = URLComponents(string: candidate),
              let scheme = components.scheme?.lowercased(),
              ["http", "https"].contains(scheme),
              components.host?.isEmpty == false
        else {
            throw LocalAPIConfigurationError.invalidBaseURL(baseURL)
        }

        var path = components.percentEncodedPath
        while path.count > 1, path.hasSuffix("/") {
            path.removeLast()
        }

        if path.isEmpty || path == "/" {
            path = "/v1/chat/completions"
        } else if !path.hasSuffix("/chat/completions") {
            path += "/chat/completions"
        }

        components.percentEncodedPath = path

        guard let url = components.url else {
            throw LocalAPIConfigurationError.invalidBaseURL(baseURL)
        }

        return url
    }
}

enum LocalAPIChatRequestBody {
    static func modelIdentifier(in data: Data) throws -> String {
        let object = try jsonObject(in: data)
        guard let model = object["model"] as? String,
              !model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else {
            throw LocalAPIRequestValidationError.missingModel
        }
        return model
    }

    static func replacingModel(in data: Data, with model: String) throws -> Data {
        var object = try jsonObject(in: data)
        guard object["messages"] is [Any] else {
            throw LocalAPIRequestValidationError.missingMessages
        }

        object["model"] = model
        return try JSONSerialization.data(withJSONObject: object)
    }

    private static func jsonObject(in data: Data) throws -> [String: Any] {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw LocalAPIRequestValidationError.invalidJSON
        }
        return object
    }
}
