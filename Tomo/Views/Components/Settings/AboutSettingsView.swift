import SwiftUI

struct LicenseInfo {
    let name: String
    let author: String
    let description: String
    let githubURL: String
    let licenseText: String
    let version: String?
}

struct LibraryResult {
    let name: String
    let nameSpecified: String
    let owner: String
    let version: String?
    let source: String
}

struct LicensePlistData: Codable {
    let preferenceSpecifiers: [PreferenceSpecifier]

    enum CodingKeys: String, CodingKey {
        case preferenceSpecifiers = "PreferenceSpecifiers"
    }
}

struct PreferenceSpecifier: Codable {
    let footerText: String?
    let license: String?
    let type: String
    let file: String?
    let title: String?

    enum CodingKeys: String, CodingKey {
        case footerText = "FooterText"
        case license = "License"
        case type = "Type"
        case file = "File"
        case title = "Title"
    }
}

struct AboutSettingsView: View {
    let contentPadding: CGFloat

    @State private var licenses: [LicenseInfo] = []

    var body: some View {
        VStack(spacing: DesignSystem.Spacing.large.rawValue) {
            FormField(label: "Open Source Libraries", systemImage: "heart.fill") {
                ScrollView {
                    VStack(spacing: DesignSystem.Spacing.medium.rawValue) {
                        ForEach(licenses, id: \.name) { license in
                            LibraryRow(
                                name: license.name,
                                author: license.author,
                                description: license.description,
                                githubURL: license.githubURL,
                                license: license.licenseText,
                                version: license.version
                            )
                        }
                    }
                }
            }

            Text("Thank you to all the open source contributors who make projects like Tomo possible!")
                .font(DesignSystem.Typography.caption)
                .foregroundStyle(DesignSystem.Colors.textSecondary)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, DesignSystem.Spacing.medium.rawValue)
        }
        .onAppear {
            loadLicenses()
        }
    }

    private func loadLicenses() {
        guard let resourcePath = Bundle.main.resourcePath else {
            return
        }

        // First load the library results to get GitHub URLs and versions
        let libraryResults = loadLibraryResults(resourcePath: resourcePath)

        let mainPlistPath = "\(resourcePath)/com.mono0926.LicensePlist.plist"

        // Check if file exists
        let fileExists = FileManager.default.fileExists(atPath: mainPlistPath)

        if !fileExists {
            // Try to find where the files actually are
            do {
                let _ = try FileManager.default.contentsOfDirectory(atPath: resourcePath)
            } catch {
            }
            return
        }

        guard let data = FileManager.default.contents(atPath: mainPlistPath) else {
            return
        }

        do {
            let decoder = PropertyListDecoder()
            let mainPlist = try decoder.decode(LicensePlistData.self, from: data)

            var loadedLicenses: [LicenseInfo] = []

            for spec in mainPlist.preferenceSpecifiers {
                if let file = spec.file, let title = spec.title, spec.type == "PSChildPaneSpecifier" {
                    let libraryName = file.components(separatedBy: "/").last ?? title

                    let licenseText = loadLicenseText(for: libraryName)

                    // Find matching library result
                    let libraryResult = libraryResults.first { result in
                        result.name == libraryName || result.nameSpecified == title
                    }

                    let license = LicenseInfo(
                        name: title,
                        author: libraryResult?.owner ?? extractAuthor(from: licenseText),
                        description: getLibraryDescription(for: title, owner: libraryResult?.owner),
                        githubURL: libraryResult?.source ?? "https://github.com",
                        licenseText: licenseText,
                        version: libraryResult?.version?.isEmpty == false ? libraryResult?.version : nil
                    )
                    loadedLicenses.append(license)
                }
            }

            // Sort alphabetically by name (case-insensitive)
            let sortedLicenses = loadedLicenses.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }

            self.licenses = sortedLicenses

        } catch {
        }
    }

    private func loadLibraryResults(resourcePath: String) -> [LibraryResult] {
        let resultPath = "\(resourcePath)/com.mono0926.LicensePlist.latest_result.txt"

        guard let content = try? String(contentsOfFile: resultPath) else {
            return []
        }

        var results: [LibraryResult] = []
        let lines = content.components(separatedBy: .newlines)

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("name:") {
                let components = trimmed.components(separatedBy: ", ")
                var name = "", nameSpecified = "", owner = "", version: String? = nil, source = ""

                for component in components {
                    let parts = component.components(separatedBy: ": ")
                    if parts.count == 2 {
                        let key = parts[0].trimmingCharacters(in: .whitespaces)
                        let value = parts[1].trimmingCharacters(in: .whitespaces)

                        switch key {
                        case "name":
                            name = value
                        case "nameSpecified":
                            nameSpecified = value
                        case "owner":
                            owner = value
                        case "version":
                            version = value.isEmpty ? nil : value
                        case "source":
                            source = value
                        default:
                            break
                        }
                    }
                }

                let result = LibraryResult(
                    name: name,
                    nameSpecified: nameSpecified,
                    owner: owner,
                    version: version,
                    source: source
                )
                results.append(result)
            }
        }

        return results
    }

    private func extractAuthor(from licenseText: String) -> String {
        let lines = licenseText.components(separatedBy: .newlines)
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.lowercased().hasPrefix("copyright") {
                if let match = trimmed.range(of: #"\(c\)\s*\d+.*?([A-Za-z\s]+)"#, options: .regularExpression) {
                    let authorPart = String(trimmed[match])
                    let components = authorPart.components(separatedBy: " ")
                    if components.count > 2 {
                        return components.dropFirst(2).joined(separator: " ").trimmingCharacters(in: .whitespaces)
                    }
                }
                let parts = trimmed.components(separatedBy: " ")
                if parts.count > 2 {
                    return parts.dropFirst(2).joined(separator: " ").trimmingCharacters(in: .whitespaces)
                }
            }
        }
        return "Unknown"
    }

    private func getLibraryDescription(for name: String, owner: String?) -> String {
        let descriptions: [String: String] = [
            "KeyboardShortcuts": "Add user-customizable global keyboard shortcuts to macOS apps",
            "swift-markdown-ui": "Display and customize Markdown text in SwiftUI",
            "SwiftOpenAI": "OpenAI API client library for Swift",
            "HotKey": "Simple global shortcuts in macOS",
            "NetworkImage": "Async image loading for SwiftUI",
            "cmark-gfm": "GitHub's fork of the cmark Markdown parser"
        ]

        if let description = descriptions[name] {
            return description
        }

        // Generate description based on owner if available
        if let owner = owner {
            return "Open source library by \(owner)"
        }

        return "Open source library"
    }

    private func loadLicenseText(for libraryName: String) -> String {
        guard let resourcePath = Bundle.main.resourcePath else {
            return "License not found"
        }

        let licensePath = "\(resourcePath)/\(libraryName).plist"

        let _ = FileManager.default.fileExists(atPath: licensePath)

        guard let data = FileManager.default.contents(atPath: licensePath) else {
            return "License file not found"
        }

        do {
            let decoder = PropertyListDecoder()
            let licensePlist = try decoder.decode(LicensePlistData.self, from: data)

            for spec in licensePlist.preferenceSpecifiers {
                if let footerText = spec.footerText {
                    return footerText
                }
            }

            return "License text not found"
        } catch {
            return "Failed to parse license: \(error.localizedDescription)"
        }
    }
}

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
