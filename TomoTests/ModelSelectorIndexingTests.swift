import Foundation
import Testing
@testable import Tomo

struct ModelSelectorIndexingTests {
    private let providerA = Provider(name: "Alpha", baseURL: "https://a.example.com", models: ["a1", "a2"])
    private let providerB = Provider(name: "Beta", baseURL: "https://b.example.com", models: ["b1", "b2", "b3"])
    private let providerC = Provider(name: "Gamma", baseURL: "https://c.example.com", models: ["c1"])

    private func multiProviderFixture() -> [(Provider, [String])] {
        [
            (providerA, providerA.models),
            (providerB, providerB.models),
            (providerC, providerC.models),
        ]
    }

    // MARK: - flattenedModels

    @Test func flattenedModelsPreservesProviderAndModelOrder() {
        let flattened = ModelSelectorIndexing.flattenedModels(from: multiProviderFixture())

        #expect(flattened.count == 6)
        #expect(flattened.map { $0.1 } == ["a1", "a2", "b1", "b2", "b3", "c1"])
        #expect(flattened[0].0.id == providerA.id)
        #expect(flattened[2].0.id == providerB.id)
        #expect(flattened[5].0.id == providerC.id)
    }

    @Test func flattenedModelsIsEmptyForNoProviders() {
        #expect(ModelSelectorIndexing.flattenedModels(from: []).isEmpty)
    }

    @Test func flattenedModelsSkipsProvidersWithNoModels() {
        let empty = Provider(name: "Empty", baseURL: "https://e.example.com", models: [])
        let flattened = ModelSelectorIndexing.flattenedModels(from: [
            (providerA, providerA.models),
            (empty, empty.models),
            (providerC, providerC.models),
        ])

        #expect(flattened.map { $0.1 } == ["a1", "a2", "c1"])
    }

    // MARK: - currentlySelectedModelIndex

    @Test func currentlySelectedModelIndexFindsModelInLaterProvider() {
        let index = ModelSelectorIndexing.currentlySelectedModelIndex(
            in: multiProviderFixture(),
            selectedProviderId: providerB.id,
            selectedModel: "b2"
        )

        #expect(index == 3)
    }

    @Test func currentlySelectedModelIndexFindsFirstModel() {
        let index = ModelSelectorIndexing.currentlySelectedModelIndex(
            in: multiProviderFixture(),
            selectedProviderId: providerA.id,
            selectedModel: "a1"
        )

        #expect(index == 0)
    }

    @Test func currentlySelectedModelIndexFindsLastModel() {
        let index = ModelSelectorIndexing.currentlySelectedModelIndex(
            in: multiProviderFixture(),
            selectedProviderId: providerC.id,
            selectedModel: "c1"
        )

        #expect(index == 5)
    }

    @Test func currentlySelectedModelIndexReturnsZeroWhenProviderIdIsNil() {
        let index = ModelSelectorIndexing.currentlySelectedModelIndex(
            in: multiProviderFixture(),
            selectedProviderId: nil,
            selectedModel: "b2"
        )

        #expect(index == 0)
    }

    @Test func currentlySelectedModelIndexReturnsZeroWhenModelIsNil() {
        let index = ModelSelectorIndexing.currentlySelectedModelIndex(
            in: multiProviderFixture(),
            selectedProviderId: providerB.id,
            selectedModel: nil
        )

        #expect(index == 0)
    }

    @Test func currentlySelectedModelIndexReturnsZeroWhenModelNotFound() {
        let index = ModelSelectorIndexing.currentlySelectedModelIndex(
            in: multiProviderFixture(),
            selectedProviderId: providerB.id,
            selectedModel: "does-not-exist"
        )

        #expect(index == 0)
    }

    @Test func currentlySelectedModelIndexRequiresMatchingProviderNotJustModelName() {
        let sharedModelName = "shared"
        let first = Provider(name: "First", baseURL: "https://1.example.com", models: [sharedModelName])
        let second = Provider(name: "Second", baseURL: "https://2.example.com", models: [sharedModelName])

        let index = ModelSelectorIndexing.currentlySelectedModelIndex(
            in: [(first, first.models), (second, second.models)],
            selectedProviderId: second.id,
            selectedModel: sharedModelName
        )

        #expect(index == 1)
    }

    @Test func currentlySelectedModelIndexReturnsZeroForEmptyProviders() {
        let index = ModelSelectorIndexing.currentlySelectedModelIndex(
            in: [],
            selectedProviderId: providerA.id,
            selectedModel: "a1"
        )

        #expect(index == 0)
    }

    // MARK: - globalIndex

    @Test func globalIndexForFirstProviderEqualsModelIndex() {
        let index = ModelSelectorIndexing.globalIndex(
            for: 0,
            modelIndex: 1,
            in: multiProviderFixture()
        )

        #expect(index == 1)
    }

    @Test func globalIndexAccumulatesPrecedingProviderModelCounts() {
        // Provider A has 2 models, so provider B's model index 1 maps to global 3.
        let index = ModelSelectorIndexing.globalIndex(
            for: 1,
            modelIndex: 1,
            in: multiProviderFixture()
        )

        #expect(index == 3)
    }

    @Test func globalIndexForThirdProvider() {
        // A (2) + B (3) = 5, then model index 0 of provider C.
        let index = ModelSelectorIndexing.globalIndex(
            for: 2,
            modelIndex: 0,
            in: multiProviderFixture()
        )

        #expect(index == 5)
    }

    @Test func globalIndexAndCurrentlySelectedAreConsistent() {
        let fixture = multiProviderFixture()
        for (providerIndex, (provider, models)) in fixture.enumerated() {
            for (modelIndex, model) in models.enumerated() {
                let global = ModelSelectorIndexing.globalIndex(
                    for: providerIndex,
                    modelIndex: modelIndex,
                    in: fixture
                )
                let selected = ModelSelectorIndexing.currentlySelectedModelIndex(
                    in: fixture,
                    selectedProviderId: provider.id,
                    selectedModel: model
                )
                #expect(global == selected)
            }
        }
    }
}
