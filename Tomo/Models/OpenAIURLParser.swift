import Foundation

class OpenAIURLParser {
    static func parseServiceURL(_ urlString: String) -> (baseURL: String, proxyPath: String?, version: String?) {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)

        var normalizedURLString = trimmed
        while normalizedURLString.hasSuffix("/") {
            normalizedURLString = String(normalizedURLString.dropLast())
        }

        let hasScheme = normalizedURLString.range(
            of: "^[a-zA-Z][a-zA-Z0-9+.-]*://",
            options: .regularExpression
        ) != nil
        let candidate = hasScheme ? normalizedURLString : "https://\(normalizedURLString)"

        guard
            let url = URL(string: candidate),
            let host = url.host, !host.isEmpty
        else {
            return (trimmed, nil, nil)
        }

        var baseComponents = URLComponents()
        baseComponents.scheme = url.scheme ?? "https"
        baseComponents.host = host
        if let port = url.port {
            baseComponents.port = port
        }

        let baseURL = baseComponents.url?.absoluteString ?? candidate

        let pathComponents = url.pathComponents.filter { $0 != "/" }
        let hasPath = !pathComponents.isEmpty

        var proxyPath = hasPath ? pathComponents.joined(separator: "/") : nil

        if let query = url.query, !query.isEmpty {
            let base = proxyPath ?? ""
            proxyPath = "\(base)?\(query)"
        }

        let version: String? = hasPath ? "" : nil

        return (baseURL, proxyPath, version)
    }
}
