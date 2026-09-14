import Foundation
import Testing
@testable import Tomo

struct LocalAPIModelsTests {
    @Test func modelIdentifierSplitsOnlyAtFirstSlash() throws {
        let identifier = try LocalAPIModelIdentifier.parse(
            "openrouter/google/gemma-3-27b-it:free"
        )

        #expect(identifier.provider == "openrouter")
        #expect(identifier.model == "google/gemma-3-27b-it:free")
    }

    @Test func providerIdentifiersUseLowercaseKebabCase() {
        #expect(
            LocalAPIModelIdentifier.make(
                provider: "Google Gemini",
                model: "gemini-3.5-flash"
            ) == "google-gemini/gemini-3.5-flash"
        )
        #expect(
            LocalAPIModelIdentifier.providerIdentifier(
                for: "  My.Custom_Provider  "
            ) == "my-custom-provider"
        )
        #expect(
            LocalAPIModelIdentifier.providerIdentifier(for: "xAI") == "xai"
        )
    }

    @Test func modelIdentifierRequiresProviderAndModel() {
        for identifier in ["gpt-4o", "/gpt-4o", "openai/", " / "] {
            do {
                _ = try LocalAPIModelIdentifier.parse(identifier)
                Issue.record("Expected \(identifier) to be rejected")
            } catch let error as LocalAPIConfigurationError {
                #expect(error == .invalidModelIdentifier)
            } catch {
                Issue.record("Unexpected error: \(error)")
            }
        }
    }

    @Test func endpointBuilderAppendsExpectedChatCompletionsPath() throws {
        #expect(
            try LocalAPIEndpointBuilder.chatCompletionsURL(
                baseURL: "https://api.openai.com/v1"
            ).absoluteString == "https://api.openai.com/v1/chat/completions"
        )
        #expect(
            try LocalAPIEndpointBuilder.chatCompletionsURL(
                baseURL: "http://localhost:11434"
            ).absoluteString == "http://localhost:11434/v1/chat/completions"
        )
        #expect(
            try LocalAPIEndpointBuilder.chatCompletionsURL(
                baseURL: "https://example.com/proxy/v1/?api-version=1"
            ).absoluteString == "https://example.com/proxy/v1/chat/completions?api-version=1"
        )
    }

    @Test func endpointBuilderDoesNotDuplicateExistingEndpoint() throws {
        let url = try LocalAPIEndpointBuilder.chatCompletionsURL(
            baseURL: "https://example.com/v1/chat/completions"
        )

        #expect(url.absoluteString == "https://example.com/v1/chat/completions")
    }

    @Test func endpointBuilderRejectsNonHTTPProtocols() {
        for baseURL in ["ftp://example.com/v1", "file:///tmp/provider"] {
            do {
                _ = try LocalAPIEndpointBuilder.chatCompletionsURL(baseURL: baseURL)
                Issue.record("Expected \(baseURL) to be rejected")
            } catch {
                // Expected.
            }
        }
    }

    @Test func requestRewriterChangesOnlyModelRoutingPrefix() throws {
        let request = Data(#"""
        {
          "model": "openai/gpt-4o-mini",
          "messages": [{"role": "user", "content": "hello"}],
          "stream": true,
          "temperature": 0.3,
          "tools": [{"type": "function", "function": {"name": "lookup"}}]
        }
        """#.utf8)

        #expect(
            try LocalAPIChatRequestBody.modelIdentifier(in: request) ==
                "openai/gpt-4o-mini"
        )

        let rewritten = try LocalAPIChatRequestBody.replacingModel(
            in: request,
            with: "gpt-4o-mini"
        )
        let object = try #require(
            JSONSerialization.jsonObject(with: rewritten) as? [String: Any]
        )

        #expect(object["model"] as? String == "gpt-4o-mini")
        #expect(object["stream"] as? Bool == true)
        #expect(object["temperature"] as? Double == 0.3)
        #expect((object["tools"] as? [[String: Any]])?.count == 1)
        #expect((object["messages"] as? [[String: Any]])?.count == 1)
    }

    @Test func requestRewriterRequiresMessagesArray() {
        let request = Data(#"{"model":"openai/gpt-4o-mini"}"#.utf8)

        do {
            _ = try LocalAPIChatRequestBody.replacingModel(
                in: request,
                with: "gpt-4o-mini"
            )
            Issue.record("Expected missing messages to be rejected")
        } catch let error as LocalAPIRequestValidationError {
            #expect(error == .missingMessages)
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }
}
