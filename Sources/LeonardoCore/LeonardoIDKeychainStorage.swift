import Foundation
import LocalAuthentication
import Security

/// Dedicated Leonardo ID service: never reads or updates guided-signing credentials.
/// macOS uses the OS-protected login keychain; iOS uses device-only unlocked
/// storage. No synchronizable items, export/recovery flow or plaintext fallback.
struct LeonardoIDKeychainStorage: LeonardoIDProtectedKeyStorage {
    struct StorageError: Error, Equatable, Sendable {
        let status: OSStatus
    }

    private let service: String
    private static let profileService = "eu.pinedatec.LeonardoMD.LeonardoID.private-keys.v1"

    init() { service = Self.profileService }

    enum Role { case device, authority }
    init(role: Role) {
        service = role == .device
            ? "eu.pinedatec.LeonardoMD.LeonardoID.device-keys.v1"
            : "eu.pinedatec.LeonardoMD.LeonardoID.registry-authority-keys.v1"
    }

    func privateKey(reference: String) throws -> Data? {
        var query = query(reference: reference)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        let context = LAContext()
        context.interactionNotAllowed = true
        query[kSecUseAuthenticationContext as String] = context
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw StorageError(status: status) }
        guard let bytes = result as? Data else { throw StorageError(status: errSecDecode) }
        return bytes
    }

    func insertPrivateKey(_ bytes: Data, reference: String) throws {
        guard bytes.count == 32 else { throw StorageError(status: errSecParam) }
        var attributes = query(reference: reference)
        attributes[kSecValueData as String] = bytes
        #if !os(macOS)
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        #endif
        // SecItemAdd is create-only: duplicates are surfaced, never overwritten.
        let status = SecItemAdd(attributes as CFDictionary, nil)
        guard status == errSecSuccess else { throw StorageError(status: status) }
    }

    func removePrivateKey(reference: String) throws {
        let status = SecItemDelete(query(reference: reference) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw StorageError(status: status) }
    }

    private func query(reference: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: reference,
         kSecAttrSynchronizable as String: false]
    }
}
