import Foundation
import Security

enum KeychainError: Error, LocalizedError {
    case itemNotFound
    case duplicateItem
    case invalidItemFormat
    case unexpectedStatus(OSStatus)

    var errorDescription: String? {
        switch self {
        case .itemNotFound:
            return "The requested item could not be found in the keychain"
        case .duplicateItem:
            return "The item already exists in the keychain"
        case .invalidItemFormat:
            return "The data retrieved from the keychain was in an unexpected format"
        case let .unexpectedStatus(status):
            return "Operation failed with status: \(status)"
        }
    }
}

enum KeychainService {
    private static let service = Bundle.main.bundleIdentifier ?? AppConfig.defaultBundleIdentifier

    // Save string value to keychain
    static func save(key: String, value: String) throws {
        guard let data = value.data(using: .utf8) else {
            throw KeychainError.invalidItemFormat
        }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecUseDataProtectionKeychain as String: true,
            kSecAttrSynchronizable as String: false,
        ]

        var addQuery = query
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlocked

        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)

        if addStatus == errSecSuccess {
            return
        }

        guard addStatus == errSecDuplicateItem else {
            throw KeychainError.unexpectedStatus(addStatus)
        }

        let attributes: [String: Any] = [
            kSecValueData as String: data,
        ]

        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)

        guard updateStatus == errSecSuccess else {
            throw KeychainError.unexpectedStatus(updateStatus)
        }
    }

    // Retrieve string value from keychain
    static func retrieve(key: String) throws -> String {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecUseDataProtectionKeychain as String: true,
            kSecAttrSynchronizable as String: false,
            kSecMatchLimit as String: kSecMatchLimitOne,
            kSecReturnData as String: true,
        ]

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)

        guard status != errSecItemNotFound else {
            throw KeychainError.itemNotFound
        }

        guard status == errSecSuccess else {
            throw KeychainError.unexpectedStatus(status)
        }

        guard let data = item as? Data,
              let value = String(data: data, encoding: .utf8)
        else {
            throw KeychainError.invalidItemFormat
        }

        return value
    }

    // Update existing value in keychain
    static func update(key: String, value: String) throws {
        guard let data = value.data(using: .utf8) else {
            throw KeychainError.invalidItemFormat
        }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecUseDataProtectionKeychain as String: true,
            kSecAttrSynchronizable as String: false,
        ]

        let attributes: [String: Any] = [
            kSecValueData as String: data,
        ]

        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)

        guard status != errSecItemNotFound else {
            throw KeychainError.itemNotFound
        }

        guard status == errSecSuccess else {
            throw KeychainError.unexpectedStatus(status)
        }
    }

    // Delete value from keychain
    static func delete(key: String) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecUseDataProtectionKeychain as String: true,
            kSecAttrSynchronizable as String: false,
        ]

        let status = SecItemDelete(query as CFDictionary)

        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.unexpectedStatus(status)
        }
    }
}

extension KeychainService {
    static func providerApiKeyAccount(for providerId: UUID) -> String {
        "provider.\(providerId.uuidString).apikey"
    }

    static func saveProviderApiKey(for providerId: UUID, apiKey: String) throws {
        try save(key: providerApiKeyAccount(for: providerId), value: apiKey)
    }

    static func retrieveProviderApiKey(for providerId: UUID) throws -> String {
        try retrieve(key: providerApiKeyAccount(for: providerId))
    }

    static func deleteProviderApiKey(for providerId: UUID) throws {
        try delete(key: providerApiKeyAccount(for: providerId))
    }

    // Legacy name-based methods retained for migration reads only.
    static func legacyProviderApiKeyAccount(for providerName: String) -> String {
        let sanitizedName = sanitizeProviderName(providerName)
        return "provider.\(sanitizedName).apikey"
    }

    static func retrieveLegacyProviderApiKey(for providerName: String) throws -> String {
        try retrieve(key: legacyProviderApiKeyAccount(for: providerName))
    }

    static func deleteLegacyProviderApiKey(for providerName: String) throws {
        try delete(key: legacyProviderApiKeyAccount(for: providerName))
    }

    private static func sanitizeProviderName(_ name: String) -> String {
        name.replacingOccurrences(of: "[^a-zA-Z0-9._-]", with: "_", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
    }
}
