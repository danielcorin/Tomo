import SwiftUI

struct FormField<Content: View>: View {
    let label: String
    let systemImage: String
    let content: Content

    init(label: String, systemImage: String, @ViewBuilder content: () -> Content) {
        self.label = label
        self.systemImage = systemImage
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.small.rawValue) {
            HStack(spacing: DesignSystem.Spacing.xs.rawValue) {
                SystemImage(
                    systemImage,
                    size: DesignSystem.Size.iconSmall,
                    color: DesignSystem.Colors.textSecondary
                )

                Text(label)
                    .font(DesignSystem.Typography.subheadline)
                    .fontWeight(.medium)
                    .foregroundColor(DesignSystem.Colors.textSecondary)
            }
            .paddingVertical(DesignSystem.Spacing.tiny)

            content
        }
    }
}
