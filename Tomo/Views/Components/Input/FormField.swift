import SwiftUI

struct FormField<Content: View, Label: View>: View {
    let label: Label
    let systemImage: String
    @ViewBuilder let content: () -> Content

    init(label: String, systemImage: String, @ViewBuilder content: @escaping () -> Content) where Label == Text {
        self.label = Text(label)
        self.systemImage = systemImage
        self.content = content
    }

    init(label: @escaping () -> Label, systemImage: String, @ViewBuilder content: @escaping () -> Content) {
        self.label = label()
        self.systemImage = systemImage
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.xs.rawValue) {
            HStack(spacing: DesignSystem.Spacing.xs.rawValue) {
                SystemImage(systemImage, size: DesignSystem.Size.iconSmall, color: DesignSystem.Colors.textSecondary)
                label
                    .foregroundColor(DesignSystem.Colors.textSecondary)
                    .font(.callout)
            }

            content()
        }
    }
}
