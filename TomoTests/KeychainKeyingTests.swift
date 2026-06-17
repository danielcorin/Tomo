import Foundation
import Testing
@testable import Tomo

struct KeychainKeyingTests {
    @Test func distinctProvidersProduceDistinctAccounts() {
        let collidingNames = ["My-Key", "my key", "my_key"]
        let providers = collidingNames.map { Provider(name: $0, baseURL: "https://example.com") }

        let accounts = providers.map { KeychainService.providerApiKeyAccount(for: $0.id) }
        let uniqueAccounts = Set(accounts)

        #expect(uniqueAccounts.count == providers.count)
    }

    @Test func accountIsStableForSameId() {
        let id = UUID()

        let first = KeychainService.providerApiKeyAccount(for: id)
        let second = KeychainService.providerApiKeyAccount(for: id)

        #expect(first == second)
    }

    @Test func distinctIdsProduceDistinctAccounts() {
        let idA = UUID()
        let idB = UUID()

        #expect(idA != idB)
        #expect(KeychainService.providerApiKeyAccount(for: idA) != KeychainService.providerApiKeyAccount(for: idB))
    }

    @Test func accountFollowsExpectedFormat() {
        let id = UUID()

        #expect(KeychainService.providerApiKeyAccount(for: id) == "provider.\(id.uuidString).apikey")
    }

    @Test func accountIsNeverEmpty() {
        let id = UUID()
        let account = KeychainService.providerApiKeyAccount(for: id)

        #expect(!account.isEmpty)
        #expect(!account.contains(".."))
    }
}
