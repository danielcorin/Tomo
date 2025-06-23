import SwiftUI
import AppKit

struct SystemPromptSettingsView: View {
    let contentPadding: CGFloat

    @EnvironmentObject private var personaManager: PersonaManager
    @State private var editingPersona: Persona?
    @State private var showingDeleteAlert = false
    @State private var personaToDelete: Persona?
    @State private var isAddButtonHovered = false
    @State private var isClearButtonHovered = false

    var body: some View {
        VStack(spacing: DesignSystem.Spacing.large.rawValue) {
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
                        VStack(spacing: DesignSystem.Spacing.medium.rawValue) {
                HStack(spacing: DesignSystem.Spacing.small.rawValue) {
                    Button(action: {
                        editingPersona = Persona(name: "", prompt: "")
                    }) {
                        HStack {
                            if personaManager.personas.isEmpty {
                                Text("No personas - create one to set a system prompt")
                                    .foregroundColor(DesignSystem.Colors.textSecondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            } else {
                                Text("Add persona")
                                    .foregroundColor(DesignSystem.Colors.textSecondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }

                            SystemImage("plus.circle.fill", size: DesignSystem.Size.iconMedium, color: .accentColor)
                        }
                        .padding(DesignSystem.Spacing.base.rawValue)
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Create new persona")
                    .conditionalMaterial(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: DesignSystem.Radius.large.rawValue))
                    .overlay(
                        RoundedRectangle(cornerRadius: DesignSystem.Radius.large.rawValue)
                            .stroke(Color.gray.opacity(DesignSystem.Opacity.light), lineWidth: DesignSystem.Layout.defaultStrokeWidth)
                    )
                    .withHoverEffectAndCursor($isAddButtonHovered)

                    // Only show clear button when there's an active persona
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
                            .padding(DesignSystem.Spacing.base.rawValue)
                            .frame(maxWidth: .infinity)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("Clear persona selection - no system prompt will be used")
                        .conditionalMaterial(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: DesignSystem.Radius.large.rawValue))
                        .overlay(
                            RoundedRectangle(cornerRadius: DesignSystem.Radius.large.rawValue)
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
                    // No persona selected placeholder
                    VStack(spacing: DesignSystem.Spacing.medium.rawValue) {
                        HStack {
                            Text("No Persona Selected")
                                .font(.headline)
                                .foregroundColor(.secondary)

                            Spacer()

                            Text("Inactive")
                                .font(.caption)
                                .fontWeight(.medium)
                                .padding(.horizontal, DesignSystem.Spacing.xs.rawValue)
                                .padding(.vertical, 4)
                                .frame(height: 20) // Fixed height to match active badge
                                .background(.gray.opacity(0.6))
                                .foregroundColor(.primary)
                                .clipShape(Capsule())
                        }

                        VStack(spacing: DesignSystem.Spacing.xs.rawValue) {
                            Text("Using default model behavior")
                                .font(.body)
                                .foregroundColor(.secondary)

                            Text("Choose a persona below to customize how the model responds")
                                .font(.caption)
                                .foregroundColor(DesignSystem.Colors.textSecondary)
                        }
                        .frame(maxHeight: .infinity, alignment: .center)
                    }
                    .padding(DesignSystem.Spacing.medium.rawValue)
                    .frame(height: 150)
                    .background(.quaternary.opacity(0.3))
                    .clipShape(RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.rawValue))
                    .overlay(
                        RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.rawValue)
                            .stroke(.quaternary, lineWidth: 1)
                    )
                }
            }
        }
    }

        private var personaListSection: some View {
        ScrollView {
            LazyVStack(spacing: DesignSystem.Spacing.small.rawValue) {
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
                        .padding(.vertical, DesignSystem.Spacing.large.rawValue)
                }
            }
            .padding(DesignSystem.Spacing.small.rawValue)
        }
        .frame(maxHeight: 300)
        .background(.quaternary.opacity(0.3))
        .clipShape(RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.rawValue))
        .overlay(
            RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.rawValue)
                .stroke(.quaternary, lineWidth: 1)
        )
    }

    private var helpText: some View {
        Text("Personas are named system prompts that provide initial instructions to the language model. Create different personas for different use cases or conversation styles.")
            .font(DesignSystem.Typography.caption)
            .foregroundStyle(DesignSystem.Colors.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, DesignSystem.Spacing.base.rawValue)
    }
}

struct SelectedPersonaCard: View {
    let persona: Persona
    @EnvironmentObject private var personaManager: PersonaManager

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.medium.rawValue) {
                        // Fixed header with name and active badge
            HStack {
                Text(persona.name)
                    .font(.headline)
                    .foregroundColor(.primary)

                Spacer()

                                // Active badge with integrated clear button
                HStack(spacing: DesignSystem.Spacing.xs.rawValue) {
                    Text("Active")
                        .font(.caption)
                        .fontWeight(.medium)

                    Button(action: {
                        personaManager.clearSelection()
                    }) {
                        SystemImage("xmark", size: 10, color: .primary)
                            .opacity(0.8)
                    }
                    .buttonStyle(.plain)
                    .help("Clear this persona")
                    .contentShape(Circle())
                }
                .padding(.horizontal, DesignSystem.Spacing.xs.rawValue)
                .padding(.vertical, 4)
                .frame(height: 20) // Fixed height to match inactive badge
                .background(.green.opacity(0.6))
                .foregroundColor(.primary)
                .clipShape(Capsule())
            }

            // Scrollable system prompt area
            if !persona.prompt.isEmpty {
                VStack(alignment: .leading, spacing: DesignSystem.Spacing.xs.rawValue) {
                    Text("System Prompt:")
                        .font(.caption)
                        .fontWeight(.medium)
                        .foregroundColor(.secondary)

                    ScrollView {
                        Text(persona.prompt)
                            .font(.body)
                            .foregroundColor(.primary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: .infinity)
                }
            } else {
                Text("No system prompt set")
                    .font(.body)
                    .foregroundColor(.secondary)
                    .italic()
                    .frame(maxHeight: .infinity, alignment: .top)
            }
        }
        .padding(DesignSystem.Spacing.medium.rawValue)
        .background(.quaternary.opacity(0.5))
        .clipShape(RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.rawValue))
        .overlay(
            RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.rawValue)
                .stroke(.quaternary, lineWidth: 1)
        )
    }
}

struct PersonaRowView: View {
    let persona: Persona
    let isSelected: Bool
    let onSelect: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    @State private var isMenuButtonHovered = false
    @State private var isRowHovered = false

    private var backgroundFill: Color {
        if isSelected {
            return Color.accentColor.opacity(0.1)
        } else if isRowHovered {
            return Color.gray.opacity(0.1)
        } else {
            return Color.clear
        }
    }

    private var borderColor: Color {
        return isSelected ? Color.accentColor.opacity(0.3) : Color.clear
    }

    var body: some View {
        HStack(spacing: DesignSystem.Spacing.medium.rawValue) {
                        HStack(spacing: DesignSystem.Spacing.small.rawValue) {
                // Selection indicator
                SystemImage(
                    isSelected ? "checkmark.circle.fill" : "circle",
                    size: DesignSystem.Size.iconMedium,
                    color: isSelected ? .accentColor : DesignSystem.Colors.textSecondary
                )

                Text(persona.name)
                    .font(.body)
                    .fontWeight(isSelected ? .semibold : .regular)
                    .foregroundColor(isSelected ? .primary : .secondary)
            }

            Spacer()

                        Menu {
                if !isSelected {
                    Button("Select") {
                        onSelect()
                    }
                }

                Button("Edit") {
                    onEdit()
                }

                Button("Delete", role: .destructive) {
                    onDelete()
                }
            } label: {
                SystemImage(
                    "ellipsis.circle",
                    size: DesignSystem.Size.iconMedium,
                    color: isMenuButtonHovered ? DesignSystem.Colors.textPrimary : DesignSystem.Colors.textSecondary
                )
            }
            .buttonStyle(.plain)
            .withHoverEffectAndCursor($isMenuButtonHovered)
        }
        .padding(DesignSystem.Spacing.medium.rawValue)
        .background(
            RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.rawValue)
                .fill(backgroundFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DesignSystem.Radius.medium.rawValue)
                .stroke(borderColor, lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            onSelect()
        }
        .onHover { hovering in
            isRowHovered = hovering
        }
        .contextMenu {
            if !isSelected {
                Button("Select") {
                    onSelect()
                }
            }

            Button("Edit") {
                onEdit()
            }

            Button("Delete", role: .destructive) {
                onDelete()
            }
        }
    }
}
