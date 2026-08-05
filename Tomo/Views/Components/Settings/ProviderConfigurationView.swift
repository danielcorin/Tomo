import SwiftUI

struct ProviderConfigurationView: View {
    @EnvironmentObject private var providerManager: ProviderConfigurationManager
    @State private var showingAddProvider = false
    @State private var showingDeleteAlert = false
    @State private var providerToDelete: Provider?
    @State private var providerToEdit: Provider?
    @State private var expandedProviderId: UUID?

    let contentPadding: CGFloat

    var body: some View {
        VStack(spacing: DesignSystem.Spacing.large.value) {
            if providerManager.providers.isEmpty {
                emptyStateView
            } else {
                ScrollView {
                    ScrollViewReader { proxy in
                        providersListView
                            .onChange(of: expandedProviderId) { _, newValue in
                                if let expandedId = newValue {
                                    withAnimation(.easeInOut(duration: DesignSystem.Duration.standard.rawValue)) {
                                        proxy.scrollTo(expandedId, anchor: .center)
                                    }
                                }
                            }
                    }
                }
            }

            addProviderButton
                .padding(.horizontal, contentPadding)
        }
        .sheet(isPresented: $showingAddProvider) {
            AddProviderView()
                .environmentObject(providerManager)
        }
        .sheet(item: $providerToEdit) { provider in
            EditProviderView(provider: provider)
                .environmentObject(providerManager)
        }
        .alert("Delete Provider", isPresented: $showingDeleteAlert) {
            Button("Cancel", role: .cancel) {}
                .keyboardShortcut(.defaultAction)
            Button("Delete", role: .destructive) {
                if let provider = providerToDelete {
                    try? providerManager.deleteProvider(provider)
                }
            }
        } message: {
            if let provider = providerToDelete {
                Text("Are you sure you want to delete \(provider.name)? This action cannot be undone.")
            }
        }
        .onAppear {
            expandedProviderId = providerManager.selectedProviderId
        }
    }

    private var emptyStateView: some View {
        VStack(spacing: DesignSystem.Spacing.medium.value) {
            SystemImage(
                "server.rack",
                size: DesignSystem.Size.iconLarge * 2,
                color: DesignSystem.Colors.textSecondary
            )

            Text("No Providers Configured")
                .font(.headline)
                .foregroundColor(DesignSystem.Colors.textSecondary)

            Text("Add a provider to start using Tomo")
                .font(.subheadline)
                .foregroundColor(DesignSystem.Colors.textSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(DesignSystem.Spacing.xxl.value)
    }

    private var providersListView: some View {
        VStack(spacing: DesignSystem.Spacing.medium.value) {
            ForEach(providerManager.providers) { provider in
                ProviderCard(
                    provider: provider,
                    isSelected: provider.id == providerManager.selectedProviderId,
                    isExpanded: provider.id == expandedProviderId,
                    onSelect: {
                        if provider.id == expandedProviderId {
                            expandedProviderId = nil
                        } else {
                            providerManager.selectProvider(provider)
                            expandedProviderId = provider.id
                        }
                    },
                    onEdit: {
                        providerToEdit = provider
                    },
                    onDelete: {
                        providerToDelete = provider
                        showingDeleteAlert = true
                    },
                    onModelSelect: { model in
                        providerManager.selectModelForProvider(provider.id, model: model)
                    },
                    onAddModel: { model in
                        providerManager.addModelToProvider(provider.id, model: model)
                    },
                    onRemoveModel: { model in
                        providerManager.removeModelFromProvider(provider.id, model: model)
                    },
                    providerManager: providerManager
                )
                .id(provider.id)
            }
        }
    }

    private var addProviderButton: some View {
        Button("Add Provider") {
            showingAddProvider = true
        }
        .buttonStyle(.borderedProminent)
        .frame(maxWidth: .infinity)
    }
}
