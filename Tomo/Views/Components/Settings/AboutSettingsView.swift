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
                    .padding(.horizontal, DesignSystem.Spacing.medium.rawValue)
                    .padding(.top, DesignSystem.Spacing.medium.rawValue)
                    .padding(.bottom, DesignSystem.Spacing.large.rawValue)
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
        print("🔍 Starting to load licenses...")

        guard let resourcePath = Bundle.main.resourcePath else {
            print("❌ Could not get bundle resource path")
            return
        }

        print("📁 Resource path: \(resourcePath)")

        // First load the library results to get GitHub URLs and versions
        let libraryResults = loadLibraryResults(resourcePath: resourcePath)
        print("📋 Loaded \(libraryResults.count) library results")

        let mainPlistPath = "\(resourcePath)/com.mono0926.LicensePlist.plist"
        print("📄 Looking for main plist at: \(mainPlistPath)")

        // Check if file exists
        let fileExists = FileManager.default.fileExists(atPath: mainPlistPath)
        print("📋 Main plist exists: \(fileExists)")

        if !fileExists {
            // Try to find where the files actually are
            do {
                let contents = try FileManager.default.contentsOfDirectory(atPath: resourcePath)
                print("📂 Resources folder contents: \(contents)")
            } catch {
                print("❌ Error reading resources folder: \(error)")
            }
            return
        }

        guard let data = FileManager.default.contents(atPath: mainPlistPath) else {
            print("❌ Could not read main plist data")
            return
        }

        print("📊 Main plist data size: \(data.count) bytes")

        do {
            let decoder = PropertyListDecoder()
            let mainPlist = try decoder.decode(LicensePlistData.self, from: data)

            print("✅ Successfully decoded main plist")
            print("🔢 Number of preference specifiers: \(mainPlist.preferenceSpecifiers.count)")

            var loadedLicenses: [LicenseInfo] = []

            for spec in mainPlist.preferenceSpecifiers {
                print("🔍 Processing spec - Type: \(spec.type), Title: \(spec.title ?? "nil"), File: \(spec.file ?? "nil")")

                if let file = spec.file, let title = spec.title, spec.type == "PSChildPaneSpecifier" {
                    print("📋 Found library: \(title)")
                    let libraryName = file.components(separatedBy: "/").last ?? title
                    print("📝 Library name for file lookup: \(libraryName)")

                    let licenseText = loadLicenseText(for: libraryName)
                    print("📄 License text length: \(licenseText.count)")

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
                    print("✅ Added license for \(title)")
                }
            }

            print("🎯 Total licenses loaded: \(loadedLicenses.count)")

            // Sort alphabetically by name (case-insensitive)
            let sortedLicenses = loadedLicenses.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }

            // Debug: Print sorted library names
            print("📚 Libraries sorted alphabetically:")
            for (index, license) in sortedLicenses.enumerated() {
                print("  \(index + 1). \(license.name)")
            }

            self.licenses = sortedLicenses

        } catch {
            print("❌ Failed to load licenses: \(error)")
        }
    }

    private func loadLibraryResults(resourcePath: String) -> [LibraryResult] {
        let resultPath = "\(resourcePath)/com.mono0926.LicensePlist.latest_result.txt"

        guard let content = try? String(contentsOfFile: resultPath) else {
            print("❌ Could not read latest_result.txt")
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
            print("❌ Could not get resource path for \(libraryName)")
            return "License not found"
        }

        let licensePath = "\(resourcePath)/\(libraryName).plist"
        print("📄 Looking for \(libraryName) license at: \(licensePath)")

        let fileExists = FileManager.default.fileExists(atPath: licensePath)
        print("📋 \(libraryName) license file exists: \(fileExists)")

        guard let data = FileManager.default.contents(atPath: licensePath) else {
            print("❌ Could not read license file for \(libraryName)")
            return "License file not found"
        }

        print("📊 \(libraryName) license data size: \(data.count) bytes")

        do {
            let decoder = PropertyListDecoder()
            let licensePlist = try decoder.decode(LicensePlistData.self, from: data)

            print("✅ Successfully decoded \(libraryName) license plist")

            for spec in licensePlist.preferenceSpecifiers {
                if let footerText = spec.footerText {
                    print("📝 Found license text for \(libraryName), length: \(footerText.count)")
                    return footerText
                }
            }

            print("❌ No footer text found in \(libraryName) license")
            return "License text not found"
        } catch {
            print("❌ Failed to parse license for \(libraryName): \(error.localizedDescription)")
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
                        .foregroundColor(DesignSystem.Colors.textSecondary)
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, DesignSystem.Spacing.small.rawValue)
                    .padding(.vertical, DesignSystem.Spacing.tiny.rawValue)
                    .background(
                        RoundedRectangle(cornerRadius: DesignSystem.Radius.base.rawValue)
                            .fill(Color.gray.opacity(0.1))
                    )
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
                            .fill(isHovered ? DesignSystem.Colors.accent.opacity(0.1) : Color.clear)
                    )
                    .onHover { hovering in
                        withAnimation(.easeInOut(duration: 0.15)) {
                            isHovered = hovering
                        }
                    }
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
