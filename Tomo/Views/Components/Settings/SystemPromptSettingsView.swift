import AppKit
import SwiftUI

struct SystemPromptSettingsView: View {
    let contentPadding: CGFloat

    @EnvironmentObject private var personaManager: PersonaManager
    @State private var editingPersona: Persona?
    @State private var showingDeleteAlert = false
    @State private var personaToDelete: Persona?
    @State private var isAddButtonHovered = false
    @State private var isClearButtonHovered = false

    var body: some View {
        VStack(spacing: DesignSystem.Spacing.large.value) {
            personaSelectionSection
            personaListSection
            helpText
        }
        .frame(maxWidth: .infinity)
        .sheet(item: $editingPersona) { persona in
            PersonaEditView(persona: persona, contentPadding: contentPadding)
                .environmentObject(personaManager)
        }
        .alert("Delete Persona", isPresented: $showingDeleteAlert) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                if let persona = personaToDelete {
                    personaManager.deletePersona(persona)
                }
            }
        } message: {
            if let persona = personaToDelete {
                Text("Are you sure you want to delete the persona '\(persona.name)'? This action cannot be undone.")
            }
        }
    }

    private var personaSelectionSection: some View {
        FormField(label: "Personas", systemImage: "person.crop.circle.fill") {
            VStack(spacing: DesignSystem.Spacing.medium.value) {
                HStack(spacing: DesignSystem.Spacing.small.value) {
                    Button(action: {
                        editingPersona = Persona(name: "", prompt: "")
                    }) {
                        HStack {
                            Text("Add persona")
                                .foregroundColor(DesignSystem.Colors.textSecondary)
                                .frame(maxWidth: .infinity, alignment: .leading)

                            SystemImage("plus.circle.fill", size: DesignSystem.Size.iconMedium, color: .accentColor)
                        }
                        .padding(DesignSystem.Spacing.base.value)
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Create new persona")
                    .conditionalMaterial(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: DesignSystem.Radius.large.value))
                    .overlay(
                        RoundedRectangle(cornerRadius: DesignSystem.Radius.large.value)
                            .stroke(Color.gray.opacity(DesignSystem.Opacity.light), lineWidth: DesignSystem.Layout.defaultStrokeWidth)
                    )
                    .withHoverEffectAndCursor($isAddButtonHovered)

                    if personaManager.selectedPersona != nil {
                        Button(action: {
                            personaManager.clearSelection()
                        }) {
                            HStack {
                                Text("Clear selected persona")
                                    .foregroundColor(DesignSystem.Colors.textSecondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)

                                SystemImage("xmark.circle.fill", size: DesignSystem.Size.iconMedium, color: .secondary)
                            }
                            .padding(DesignSystem.Spacing.base.value)
                            .frame(maxWidth: .infinity)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("Clear persona selection - no system prompt will be used")
                        .conditionalMaterial(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: DesignSystem.Radius.large.value))
                        .overlay(
                            RoundedRectangle(cornerRadius: DesignSystem.Radius.large.value)
                                .stroke(Color.gray.opacity(DesignSystem.Opacity.light), lineWidth: DesignSystem.Layout.defaultStrokeWidth)
                        )
                        .withHoverEffectAndCursor($isClearButtonHovered)
                        .transition(.asymmetric(insertion: .scale.combined(with: .opacity), removal: .opacity))
                    }
                }

                if let selectedPersona = personaManager.selectedPersona {
                    SelectedPersonaCard(persona: selectedPersona)
                        .frame(height: 150)
                } else {
                    noPersonaPlaceholder
                }
            }
        }
    }

    @ViewBuilder
    private var noPersonaPlaceholder: some View {
        VStack(spacing: DesignSystem.Spacing.medium.value) {
            HStack {
                Text("No Persona Selected")
                    .font(.headline)
                    .foregroundColor(.secondary)

                Spacer()

                Text("Inactive")
                    .font(.caption)
                    .fontWeight(.medium)
                    .padding(.horizontal, DesignSystem.Spacing.xs.value)
                    .padding(.vertical, 4)
                    .frame(height: 20)
                    .background(.gray.opacity(0.6))
                    .foregroundColor(.primary)
                    .clipShape(Capsule())
            }

            VStack(spacing: DesignSystem.Spacing.xs.value) {
                Text("Using default model behavior")
                    .font(.body)
                    .foregroundColor(.secondary)

                Text(personaManager.personas.isEmpty ?
                    "Create a persona above to customize how the model responds" :
                    "Choose a persona below to customize how the model responds")
                    .font(.caption)
                    .foregroundColor(DesignSystem.Colors.textSecondary)
            }
            .frame(maxHeight: .infinity, alignment: .center)
        }
        .padding(DesignSystem.Spacing.medium.value)
        .frame(height: 150)
        .background(.quaternary.opacity(0.3))
        .clipShape(RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.value))
        .overlay(
            RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.value)
                .stroke(.quaternary, lineWidth: 1)
        )
    }

    private var personaListSection: some View {
        ScrollView {
            LazyVStack(spacing: DesignSystem.Spacing.small.value) {
                if !personaManager.personas.isEmpty {
                    ForEach(personaManager.personas) { persona in
                        PersonaRowView(
                            persona: persona,
                            isSelected: personaManager.selectedPersona?.id == persona.id,
                            onSelect: { personaManager.selectPersona(persona) },
                            onEdit: {
                                editingPersona = persona
                            },
                            onDelete: {
                                personaToDelete = persona
                                showingDeleteAlert = true
                            }
                        )
                    }
                } else {
                    Text("No personas created yet")
                        .foregroundColor(DesignSystem.Colors.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, DesignSystem.Spacing.large.value)
                }
            }
            .padding(DesignSystem.Spacing.small.value)
        }
        .frame(maxHeight: 300)
        .background(.quaternary.opacity(0.3))
        .clipShape(RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.value))
        .overlay(
            RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.value)
                .stroke(.quaternary, lineWidth: 1)
        )
    }

    private var helpText: some View {
        Text("Personas are named system prompts that provide initial instructions to the language model. Create different personas for different use cases or conversation styles.")
            .font(DesignSystem.Typography.caption)
            .foregroundStyle(DesignSystem.Colors.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, DesignSystem.Spacing.base.value)
    }
}
