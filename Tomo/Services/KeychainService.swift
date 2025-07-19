import Foundation
import LocalAuthentication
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
    private static let service = Bundle.main.bundleIdentifier ?? "com.Tomo.app"

    // Save string value to keychain
    static func save(key: String, value: String) throws {
        guard let data = value.data(using: .utf8) else {
            throw KeychainError.invalidItemFormat
        }

        // Create access control object
        let access = SecAccessControlCreateWithFlags(
            nil,
            kSecAttrAccessibleWhenUnlocked,
            [],
            nil
        )

        // Create LAContext
        let authContext = LAContext()
        // Set to false to allow authentication UI when needed
        authContext.interactionNotAllowed = false

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecValueData as String: data,
            kSecAttrAccessControl as String: access as Any,
            kSecUseAuthenticationContext as String: authContext,
        ]

        // Delete any existing item
        SecItemDelete(query as CFDictionary)

        // Add the item to the keychain
        let status = SecItemAdd(query as CFDictionary, nil)

        guard status == errSecSuccess else {
            throw KeychainError.unexpectedStatus(status)
        }
    }

    // Retrieve string value from keychain
    static func retrieve(key: String) throws -> String {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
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
        ]

        let status = SecItemDelete(query as CFDictionary)

        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.unexpectedStatus(status)
        }
    }
}

extension KeychainService {
    private static func sanitizeProviderName(_ name: String) -> String {
        name.replacingOccurrences(of: "[^a-zA-Z0-9._-]", with: "_", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
    }

    static func saveProviderApiKey(for providerName: String, apiKey: String) throws {
        let sanitizedName = sanitizeProviderName(providerName)
        let key = "provider.\(sanitizedName).apikey"
        try save(key: key, value: apiKey)
    }

    static func retrieveProviderApiKey(for providerName: String) throws -> String {
        let sanitizedName = sanitizeProviderName(providerName)
        let key = "provider.\(sanitizedName).apikey"
        return try retrieve(key: key)
    }

    static func deleteProviderApiKey(for providerName: String) throws {
        let sanitizedName = sanitizeProviderName(providerName)
        let key = "provider.\(sanitizedName).apikey"
        try delete(key: key)
    }

    // Legacy methods for UUID-based keys (for migration)
    static func saveProviderApiKey(for providerId: UUID, apiKey: String) throws {
        let key = "provider.\(providerId.uuidString).apikey"
        try save(key: key, value: apiKey)
    }

    static func retrieveProviderApiKey(for providerId: UUID) throws -> String {
        let key = "provider.\(providerId.uuidString).apikey"
        return try retrieve(key: key)
    }

    static func deleteProviderApiKey(for providerId: UUID) throws {
        let key = "provider.\(providerId.uuidString).apikey"
        try delete(key: key)
    }
}
