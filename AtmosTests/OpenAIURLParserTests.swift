import XCTest
@testable import Atmos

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
        XCTAssertNil(proxyPath) // The v1 is considered the version
        XCTAssertEqual(version, "v1")
    }

    func testGoogleAPI() {
        let url = "https://generativelanguage.googleapis.com/v1beta/"
        let (baseURL, proxyPath, version) = OpenAIURLParser.parseServiceURL(url)

        XCTAssertEqual(baseURL, "https://generativelanguage.googleapis.com")
        XCTAssertNil(proxyPath)
        XCTAssertEqual(version, "v1beta")
    }

    func testOpenAIAPI() {
        let url = "https://api.openai.com/v1/"
        let (baseURL, proxyPath, version) = OpenAIURLParser.parseServiceURL(url)

        XCTAssertEqual(baseURL, "https://api.openai.com")
        XCTAssertNil(proxyPath)
        XCTAssertEqual(version, "v1")
    }

    func testOpenRouterAPI() {
        let url = "https://openrouter.ai/api/v1"
        let (baseURL, proxyPath, version) = OpenAIURLParser.parseServiceURL(url)

        XCTAssertEqual(baseURL, "https://openrouter.ai")
        XCTAssertEqual(proxyPath, "api")
        XCTAssertEqual(version, "v1")
    }

    func testTrailingSlashes() {
        // OpenAI with multiple trailing slashes
        let url1 = "https://api.openai.com/v1////"
        let (baseURL1, proxyPath1, version1) = OpenAIURLParser.parseServiceURL(url1)

        XCTAssertEqual(baseURL1, "https://api.openai.com")
        XCTAssertNil(proxyPath1)
        XCTAssertEqual(version1, "v1")

        // OpenRouter with trailing slash
        let url2 = "https://openrouter.ai/api/v1/"
        let (baseURL2, proxyPath2, version2) = OpenAIURLParser.parseServiceURL(url2)

        XCTAssertEqual(baseURL2, "https://openrouter.ai")
        XCTAssertEqual(proxyPath2, "api")
        XCTAssertEqual(version2, "v1")
    }
}
