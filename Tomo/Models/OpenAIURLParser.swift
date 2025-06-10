import Foundation

/// A utility class for parsing OpenAI-compatible service URLs
class OpenAIURLParser {

    /// Parse an OpenAI-compatible URL to determine the appropriate parameters for service creation
    /// - Parameter urlString: The base URL string entered by the user
    /// - Returns: A tuple containing the required parameters for OpenAIServiceFactory.service
    static func parseServiceURL(_ urlString: String) -> (baseURL: String, proxyPath: String?, version: String?) {
        // Remove any trailing slashes for consistent parsing
        var normalizedURLString = urlString
        while normalizedURLString.hasSuffix("/") {
            normalizedURLString = String(normalizedURLString.dropLast())
        }

        guard let url = URL(string: normalizedURLString) else {
            // Return default values if URL is invalid
            return (urlString, nil, nil)
        }

        // Extract the host with scheme
        var baseComponents = URLComponents()
        baseComponents.scheme = url.scheme
        baseComponents.host = url.host
        if let port = url.port {
            baseComponents.port = port
        }

        let baseURL = baseComponents.url?.absoluteString ?? urlString

        // Process path components
        let pathComponents = url.pathComponents.filter { $0 != "/" }

        // Handle path components
        if pathComponents.isEmpty {
            // No path components (e.g., http://localhost:11434)
            return (baseURL, nil, nil)
        } else {
            // Join all path components as proxy path
            let proxyPath = pathComponents.joined(separator: "/")
            return (baseURL, proxyPath, "")
        }
    }
}
