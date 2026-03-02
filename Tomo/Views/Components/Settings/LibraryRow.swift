import SwiftUI

struct LibraryRow: View {
    let name: String
    let author: String
    let description: String
    let githubURL: String
    let license: String
    let version: String?

    @State private var isHovered = false
    @State private var isLicenseButtonHovered = false
    @State private var isGitHubButtonHovered = false
    @State private var showLicensePopover = false

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.small.rawValue) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: DesignSystem.Spacing.tiny.rawValue) {
                        Text(name)
                            .font(DesignSystem.Typography.headline)
                            .foregroundColor(DesignSystem.Colors.textPrimary)

                        if let version = version {
                            Text("v\(version)")
                                .font(DesignSystem.Typography.caption)
                                .foregroundColor(DesignSystem.Colors.textSecondary)
                                .padding(.horizontal, DesignSystem.Spacing.tiny.rawValue)
                                .padding(.vertical, 1)
                                .background(
                                    RoundedRectangle(cornerRadius: 3)
                                        .fill(DesignSystem.Colors.accent.opacity(0.1))
                                )
                        }
                    }

                    Text("by \(author)")
                        .font(DesignSystem.Typography.caption)
                        .foregroundColor(DesignSystem.Colors.textSecondary)
                }

                Spacer()

                HStack(spacing: DesignSystem.Spacing.small.rawValue) {
                    Button(action: {
                        showLicensePopover = true
                    }) {
                        HStack(spacing: DesignSystem.Spacing.tiny.rawValue) {
                            Image(systemName: "doc.text")
                                .font(.system(size: DesignSystem.Size.iconSmall))
                            Text("License")
                                .font(DesignSystem.Typography.caption)
                        }
                        .foregroundColor(isLicenseButtonHovered ? DesignSystem.Colors.textPrimary : DesignSystem.Colors.textSecondary)
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, DesignSystem.Spacing.small.rawValue)
                    .padding(.vertical, DesignSystem.Spacing.tiny.rawValue)
                    .background(
                        RoundedRectangle(cornerRadius: DesignSystem.Radius.base.rawValue)
                            .fill(isLicenseButtonHovered ? DesignSystem.Colors.textSecondary.opacity(0.1) : Color.gray.opacity(0.1))
                    )
                    .contentShape(RoundedRectangle(cornerRadius: DesignSystem.Radius.base.rawValue))
                    .withHoverEffectAndCursor($isLicenseButtonHovered)
                    .popover(isPresented: $showLicensePopover, arrowEdge: .bottom) {
                        ScrollView {
                            Text(license)
                                .font(.system(.caption, design: .monospaced))
                                .foregroundColor(DesignSystem.Colors.textPrimary)
                                .textSelection(.enabled)
                                .padding()
                        }
                        .frame(width: 500, height: 400)
                    }

                    Button(action: {
                        if let url = URL(string: githubURL) {
                            NSWorkspace.shared.open(url)
                        }
                    }) {
                        HStack(spacing: DesignSystem.Spacing.tiny.rawValue) {
                            Image(systemName: "link")
                                .font(.system(size: DesignSystem.Size.iconSmall))
                            Text("GitHub")
                                .font(DesignSystem.Typography.caption)
                        }
                        .foregroundColor(DesignSystem.Colors.accent)
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, DesignSystem.Spacing.small.rawValue)
                    .padding(.vertical, DesignSystem.Spacing.tiny.rawValue)
                    .background(
                        RoundedRectangle(cornerRadius: DesignSystem.Radius.base.rawValue)
                            .fill(isGitHubButtonHovered ? DesignSystem.Colors.accent.opacity(0.1) : Color.blue.opacity(0.05))
                    )
                    .contentShape(RoundedRectangle(cornerRadius: DesignSystem.Radius.base.rawValue))
                    .withHoverEffectAndCursor($isGitHubButtonHovered)
                }
            }

            Text(description)
                .font(DesignSystem.Typography.body)
                .foregroundColor(DesignSystem.Colors.textSecondary)
                .lineLimit(2)
        }
        .padding(DesignSystem.Spacing.medium.rawValue)
        .frame(maxWidth: .infinity, alignment: .leading)
        .conditionalMaterial(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: DesignSystem.Radius.large.rawValue))
        .overlay(
            RoundedRectangle(cornerRadius: DesignSystem.Radius.large.rawValue)
                .stroke(Color.gray.opacity(DesignSystem.Opacity.light), lineWidth: DesignSystem.Layout.defaultStrokeWidth)
        )
    }
}
