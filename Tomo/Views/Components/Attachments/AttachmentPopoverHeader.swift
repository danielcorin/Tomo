import SwiftUI

/// Shared header for attachment preview popovers: source icon, title,
/// timestamp subtitle, and an optional trailing accessory (e.g. a copy button).
struct AttachmentPopoverHeader<Accessory: View>: View {
    let sourceApp: String?
    let bundleIdentifier: String?
    let fallbackSymbol: String
    let title: String
    let subtitle: String?
    @ViewBuilder let accessory: () -> Accessory

    init(
        sourceApp: String?,
        bundleIdentifier: String?,
        fallbackSymbol: String,
        title: String,
        subtitle: String?,
        @ViewBuilder accessory: @escaping () -> Accessory
    ) {
        self.sourceApp = sourceApp
        self.bundleIdentifier = bundleIdentifier
        self.fallbackSymbol = fallbackSymbol
        self.title = title
        self.subtitle = subtitle
        self.accessory = accessory
    }

    private var appIcon: NSImage? {
        if let bundleIdentifier = bundleIdentifier,
           let icon = NSWorkspace.shared.appIcon(forBundleIdentifier: bundleIdentifier) {
            return icon
        }
        if let sourceApp = sourceApp {
            return NSWorkspace.shared.appIcon(for: sourceApp)
        }
        return nil
    }

    var body: some View {
        HStack(spacing: DesignSystem.Spacing.small.rawValue) {
            if let appIcon = appIcon {
                Image(nsImage: appIcon)
                    .resizable()
                    .frame(width: DesignSystem.Size.iconXLarge, height: DesignSystem.Size.iconXLarge)
            } else {
                SystemImage(fallbackSymbol, size: DesignSystem.Size.iconLarge)
                    .frame(width: DesignSystem.Size.iconXLarge, height: DesignSystem.Size.iconXLarge)
            }

            VStack(alignment: .leading, spacing: DesignSystem.Spacing.tiny.rawValue) {
                Text(title)
                    .font(DesignSystem.Typography.headline)
                    .lineLimit(1)
                    .truncationMode(.middle)

                if let subtitle = subtitle {
                    Text(subtitle)
                        .font(DesignSystem.Typography.caption)
                        .foregroundColor(DesignSystem.Colors.textSecondary)
                }
            }

            Spacer(minLength: DesignSystem.Spacing.base.rawValue)

            accessory()
        }
    }
}

extension AttachmentPopoverHeader where Accessory == EmptyView {
    init(
        sourceApp: String?,
        bundleIdentifier: String?,
        fallbackSymbol: String,
        title: String,
        subtitle: String?
    ) {
        self.init(
            sourceApp: sourceApp,
            bundleIdentifier: bundleIdentifier,
            fallbackSymbol: fallbackSymbol,
            title: title,
            subtitle: subtitle,
            accessory: { EmptyView() }
        )
    }
}
