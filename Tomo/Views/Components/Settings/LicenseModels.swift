import Foundation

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
