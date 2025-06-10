import XCTest
@testable import Tomo

final class OpenAIURLParserTests: XCTestCase {

    func testOllama() {
        let url = "http://localhost:11434"
        let (baseURL, proxyPath, version) = OpenAIURLParser.parseServiceURL(url)

        XCTAssertEqual(baseURL, "http://localhost:11434")
        XCTAssertNil(proxyPath)
        XCTAssertNil(version)
    }

    func testAnthropicAPI() {
        let url = "https://api.anthropic.com/v1/"
        let (baseURL, proxyPath, version) = OpenAIURLParser.parseServiceURL(url)

        XCTAssertEqual(baseURL, "https://api.anthropic.com")
        XCTAssertEqual(proxyPath, "v1")
        XCTAssertEqual(version, "")
    }

    func testGoogleAPI() {
        let url = "https://generativelanguage.googleapis.com/v1beta/"
        let (baseURL, proxyPath, version) = OpenAIURLParser.parseServiceURL(url)

        XCTAssertEqual(baseURL, "https://generativelanguage.googleapis.com")
        XCTAssertEqual(proxyPath, "v1beta")
        XCTAssertEqual(version, "")
    }

    func testOpenAIAPI() {
        let url = "https://api.openai.com/v1/"
        let (baseURL, proxyPath, version) = OpenAIURLParser.parseServiceURL(url)

        XCTAssertEqual(baseURL, "https://api.openai.com")
        XCTAssertEqual(proxyPath, "v1")
        XCTAssertEqual(version, "")
    }

    func testOpenRouterAPI() {
        let url = "https://openrouter.ai/api/v1"
        let (baseURL, proxyPath, version) = OpenAIURLParser.parseServiceURL(url)

        XCTAssertEqual(baseURL, "https://openrouter.ai")
        XCTAssertEqual(proxyPath, "api/v1")
        XCTAssertEqual(version, "")
    }

    func testTrailingSlashes() {
        // OpenAI with multiple trailing slashes
        let url1 = "https://api.openai.com/v1////"
        let (baseURL1, proxyPath1, version1) = OpenAIURLParser.parseServiceURL(url1)

        XCTAssertEqual(baseURL1, "https://api.openai.com")
        XCTAssertEqual(proxyPath1, "v1")
        XCTAssertEqual(version1, "")

        // OpenRouter with trailing slash
        let url2 = "https://openrouter.ai/api/v1/"
        let (baseURL2, proxyPath2, version2) = OpenAIURLParser.parseServiceURL(url2)

        XCTAssertEqual(baseURL2, "https://openrouter.ai")
        XCTAssertEqual(proxyPath2, "api/v1")
        XCTAssertEqual(version2, "")
    }

    func testComplexProxyPaths() {
        // Test URLs with multiple path components that should be joined
        let url1 = "https://workspace.databricks.com/serving-endpoints"
        let (baseURL1, proxyPath1, version1) = OpenAIURLParser.parseServiceURL(url1)

        XCTAssertEqual(baseURL1, "https://workspace.databricks.com")
        XCTAssertEqual(proxyPath1, "serving-endpoints")
        XCTAssertEqual(version1, "")

        // Test with multiple non-version path components
        let url2 = "https://example.com/path/to/service"
        let (baseURL2, proxyPath2, version2) = OpenAIURLParser.parseServiceURL(url2)

        XCTAssertEqual(baseURL2, "https://example.com")
        XCTAssertEqual(proxyPath2, "path/to/service")
        XCTAssertEqual(version2, "")
    }
}
