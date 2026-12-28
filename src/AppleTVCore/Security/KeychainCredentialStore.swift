import Foundation
import Security

/// macOS Keychain implementation of `CredentialStoring` using device-only access protection.
public final class KeychainCredentialStore: CredentialStoring, @unchecked Sendable {
    public let service: String
    private let lock = NSLock()

    public init(service: String = "com.tkoresearch.appletv-remote") {
        self.service = service
    }

    public func loadCredentials(for deviceID: String) throws -> PairingCredentials? {
        lock.lock()
        defer { lock.unlock() }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: deviceID,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound {
            return nil
        }
        guard status == errSecSuccess, let data = result as? Data else {
            throw AppleTVError.keychainError(status: status)
        }
        return try JSONDecoder().decode(PairingCredentials.self, from: data)
    }

    public func saveCredentials(_ credentials: PairingCredentials) throws {
        lock.lock()
        defer { lock.unlock() }

        let encoded = try JSONEncoder().encode(credentials)
        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: credentials.deviceID
        ]

        let attributes: [String: Any] = [
            kSecValueData as String: encoded,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]

        let updateStatus = SecItemUpdate(baseQuery as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess {
            return
        }
        if updateStatus != errSecItemNotFound {
            throw AppleTVError.keychainError(status: updateStatus)
        }

        var addQuery = baseQuery
        for (k, v) in attributes {
            addQuery[k] = v
        }
        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        guard addStatus == errSecSuccess else {
            throw AppleTVError.keychainError(status: addStatus)
        }
    }

    public func deleteCredentials(for deviceID: String) throws {
        lock.lock()
        defer { lock.unlock() }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: deviceID
        ]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw AppleTVError.keychainError(status: status)
        }
    }
}

/// Thread-safe in-memory credential store for deterministic unit/integration testing.
public final class InMemoryCredentialStore: CredentialStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String: PairingCredentials] = [:]

    public init() {}

    public func loadCredentials(for deviceID: String) throws -> PairingCredentials? {
        lock.lock()
        defer { lock.unlock() }
        return storage[deviceID]
    }

    public func saveCredentials(_ credentials: PairingCredentials) throws {
        lock.lock()
        defer { lock.unlock() }
        storage[credentials.deviceID] = credentials
    }

    public func deleteCredentials(for deviceID: String) throws {
        lock.lock()
        defer { lock.unlock() }
        storage.removeValue(forKey: deviceID)
    }

    public func allDeviceIDs() -> [String] {
        lock.lock()
        defer { lock.unlock() }
        return Array(storage.keys).sorted()
    }
}
