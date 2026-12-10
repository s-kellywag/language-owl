import Foundation
import Security

protocol SecretStore {
    func get(_ key: String) -> String?
    func set(_ value: String?, for key: String)
}

/// The GitHub access lives only here, in the phone's Keychain. It is never written to a file.
struct KeychainStore: SecretStore {
    var service = "languageowl.github"

    private func query(_ key: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: key]
    }

    func get(_ key: String) -> String? {
        var q = query(key)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }

    func set(_ value: String?, for key: String) {
        SecItemDelete(query(key) as CFDictionary)
        guard let value, let d = value.data(using: .utf8) else { return }
        var q = query(key)
        q[kSecValueData as String] = d
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(q as CFDictionary, nil)
    }
}

final class MemorySecretStore: SecretStore {
    private var values: [String: String] = [:]
    func get(_ key: String) -> String? { values[key] }
    func set(_ value: String?, for key: String) { values[key] = value }
}

enum SecretKey {
    static let accessToken = "access-token"
    static let refreshToken = "refresh-token"
    static let expiresAt = "expires-at"
}
