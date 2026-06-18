@testable import Tomo
import XCTest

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
        let url1 = "https://api.openai.com/v1////"
        let (baseURL1, proxyPath1, version1) = OpenAIURLParser.parseServiceURL(url1)

        XCTAssertEqual(baseURL1, "https://api.openai.com")
        XCTAssertEqual(proxyPath1, "v1")
        XCTAssertEqual(version1, "")

        let url2 = "https://openrouter.ai/api/v1/"
        let (baseURL2, proxyPath2, version2) = OpenAIURLParser.parseServiceURL(url2)

        XCTAssertEqual(baseURL2, "https://openrouter.ai")
        XCTAssertEqual(proxyPath2, "api/v1")
        XCTAssertEqual(version2, "")
    }

    func testComplexProxyPaths() {
        let url1 = "https://workspace.databricks.com/serving-endpoints"
        let (baseURL1, proxyPath1, version1) = OpenAIURLParser.parseServiceURL(url1)

        XCTAssertEqual(baseURL1, "https://workspace.databricks.com")
        XCTAssertEqual(proxyPath1, "serving-endpoints")
        XCTAssertEqual(version1, "")

        let url2 = "https://example.com/path/to/service"
        let (baseURL2, proxyPath2, version2) = OpenAIURLParser.parseServiceURL(url2)

        XCTAssertEqual(baseURL2, "https://example.com")
        XCTAssertEqual(proxyPath2, "path/to/service")
        XCTAssertEqual(version2, "")
    }

    // MARK: - Version semantics

    func testPathBearingURLReturnsEmptyVersionToAvoidDuplicateV1() {
        let url = "https://openrouter.ai/api/v1"
        let (_, proxyPath, version) = OpenAIURLParser.parseServiceURL(url)

        XCTAssertEqual(proxyPath, "api/v1")
        XCTAssertEqual(version, "", "path-bearing URLs must use \"\" so SwiftOpenAI does not append a second /v1")
    }

    func testHostOnlyURLReturnsNilVersionSoDefaultV1IsAppended() {
        let url = "http://localhost:11434"
        let (_, proxyPath, version) = OpenAIURLParser.parseServiceURL(url)

        XCTAssertNil(proxyPath)
        XCTAssertNil(version, "host-only URLs must return nil so the default /v1 is appended")
    }

    // MARK: - Scheme-less hosts

    func testSchemelessHostWithPort() {
        let url = "localhost:11434"
        let (baseURL, proxyPath, version) = OpenAIURLParser.parseServiceURL(url)

        XCTAssertEqual(baseURL, "https://localhost:11434")
        XCTAssertNil(proxyPath)
        XCTAssertNil(version)
    }

    func testSchemelessHostWithPortAndPath() {
        let url = "localhost:11434/v1"
        let (baseURL, proxyPath, version) = OpenAIURLParser.parseServiceURL(url)

        XCTAssertEqual(baseURL, "https://localhost:11434")
        XCTAssertEqual(proxyPath, "v1")
        XCTAssertEqual(version, "")
    }

    func testSchemelessHostOnly() {
        let url = "api.example.com/v1"
        let (baseURL, proxyPath, version) = OpenAIURLParser.parseServiceURL(url)

        XCTAssertEqual(baseURL, "https://api.example.com")
        XCTAssertEqual(proxyPath, "v1")
        XCTAssertEqual(version, "")
    }

    // MARK: - http vs https schemes

    func testHTTPSchemePreserved() {
        let url = "http://api.example.com/v1"
        let (baseURL, proxyPath, version) = OpenAIURLParser.parseServiceURL(url)

        XCTAssertEqual(baseURL, "http://api.example.com")
        XCTAssertEqual(proxyPath, "v1")
        XCTAssertEqual(version, "")
    }

    func testHTTPSSchemePreserved() {
        let url = "https://api.example.com/v1"
        let (baseURL, proxyPath, version) = OpenAIURLParser.parseServiceURL(url)

        XCTAssertEqual(baseURL, "https://api.example.com")
        XCTAssertEqual(proxyPath, "v1")
        XCTAssertEqual(version, "")
    }

    func testSchemelessDefaultsToHTTPS() {
        let url = "api.openai.com/v1"
        let (baseURL, _, _) = OpenAIURLParser.parseServiceURL(url)

        XCTAssertTrue(baseURL.hasPrefix("https://"))
    }

    // MARK: - Query strings

    func testQueryStringPreservedWithPath() {
        let url = "https://api.example.com/v1?api-version=2024-02-01"
        let (baseURL, proxyPath, version) = OpenAIURLParser.parseServiceURL(url)

        XCTAssertEqual(baseURL, "https://api.example.com")
        XCTAssertEqual(proxyPath, "v1?api-version=2024-02-01")
        XCTAssertEqual(version, "")
    }

    func testQueryStringPreservedWithoutPath() {
        let url = "https://api.example.com?key=value"
        let (baseURL, proxyPath, version) = OpenAIURLParser.parseServiceURL(url)

        XCTAssertEqual(baseURL, "https://api.example.com")
        XCTAssertEqual(proxyPath, "?key=value")
        XCTAssertNil(version)
    }

    func testQueryStringWithSchemelessHost() {
        let url = "api.example.com/v1?foo=bar"
        let (baseURL, proxyPath, version) = OpenAIURLParser.parseServiceURL(url)

        XCTAssertEqual(baseURL, "https://api.example.com")
        XCTAssertEqual(proxyPath, "v1?foo=bar")
        XCTAssertEqual(version, "")
    }

    // MARK: - No double slash in baseURL

    func testBaseURLNeverContainsDoubleSlashInHost() {
        let inputs = [
            "http://localhost:11434",
            "localhost:11434",
            "https://api.openai.com/v1/",
            "https://openrouter.ai/api/v1",
            "api.example.com/v1?foo=bar",
        ]

        for input in inputs {
            let (baseURL, _, _) = OpenAIURLParser.parseServiceURL(input)
            let hostPart = baseURL.replacingOccurrences(of: "https://", with: "")
                .replacingOccurrences(of: "http://", with: "")
            XCTAssertFalse(hostPart.contains("//"), "baseURL should not contain double slash for \(input)")
        }
    }

    // MARK: - Invalid input

    func testEmptyStringReturnsInputUnchanged() {
        let url = ""
        let (baseURL, proxyPath, version) = OpenAIURLParser.parseServiceURL(url)

        XCTAssertEqual(baseURL, "")
        XCTAssertNil(proxyPath)
        XCTAssertNil(version)
    }
}
