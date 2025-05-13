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

        // Default values
        var proxyPath: String? = nil
        var version: String? = nil

        // Handle different URL structures
        if pathComponents.isEmpty {
            // No path components (e.g., http://localhost:11434)
            return (baseURL, nil, nil)
        }

        // Determine if the first component is a version (starts with 'v')
        let firstComponent = pathComponents[0]
        if firstComponent.lowercased().hasPrefix("v") {
            // First component is a version (e.g., v1, v1beta)
            version = firstComponent

            // If there are more components, the next one is the proxy path
            if pathComponents.count > 1 {
                proxyPath = pathComponents[1]
            }
        } else {
            // First component is not a version, so it's a proxy path
            proxyPath = firstComponent

            // If there's a second component that looks like a version, use it
            if pathComponents.count > 1 && pathComponents[1].lowercased().hasPrefix("v") {
                version = pathComponents[1]
            }
        }

        return (baseURL, proxyPath, version)
    }
}
