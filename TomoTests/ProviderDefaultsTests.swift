import Foundation
import Testing
@testable import Tomo

struct ProviderDefaultsTests {
    @Test func preconfiguredProviderNamesAreUnique() {
        let names = Provider.preConfiguredProviders.map(\.name)

        #expect(Set(names).count == names.count)
    }

    @Test func everyPreconfiguredProviderSelectsAListedModel() {
        for provider in Provider.preConfiguredProviders {
            #expect(provider.selectedModel != nil)
            #expect(provider.models.contains(provider.selectedModel ?? ""))
        }
    }

    @Test func everyPreconfiguredProviderHasAValidBaseURL() {
        for provider in Provider.preConfiguredProviders {
            let url = URL(string: provider.baseURL)

            #expect(url?.scheme != nil)
            #expect(url?.host != nil)
        }
    }

    @Test func geminiUsesGoogleOpenAICompatibilityEndpoint() {
        let gemini = Provider.preConfiguredProviders.first { $0.name == "Google Gemini" }

        #expect(gemini?.baseURL == "https://generativelanguage.googleapis.com/v1beta/openai/")
    }

    @Test func cloudProviderDefaultsLinkToModelAndApiKeyDocumentation() {
        let cloudProviders = Provider.preConfiguredProviders.filter { $0.name != "Ollama" }

        for provider in cloudProviders {
            #expect(ProviderURLs.modelListUrls[provider.baseURL] != nil)
            #expect(ProviderURLs.apiKeyUrls[provider.baseURL] != nil)
        }
    }

    @Test func anthropicAndOpenRouterUseCurrentAPIKeyPages() {
        #expect(
            ProviderURLs.apiKeyUrls["https://api.anthropic.com/v1"] ==
                "https://platform.claude.com/settings/keys"
        )
        #expect(
            ProviderURLs.apiKeyUrls["https://openrouter.ai/api/v1/"] ==
                "https://openrouter.ai/workspaces/default/keys"
        )
    }
}
