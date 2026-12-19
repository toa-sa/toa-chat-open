import Foundation
import Security

protocol KeychainStore: AnyObject {
    func set(_ data: Data, for key: String) throws
    func get(_ key: String) throws -> Data?
    func delete(_ key: String) throws
}

enum KeychainKey {
    static func provider(_ id: UUID) -> String { "provider.\(id.uuidString.lowercased())" }
    static let agentPassword = "agent.server.password"
    static let agentServerURL = "agent.server.url"
    static let agentServerURLLocal = "agent.server.url.local"
    static let agentServerURLLocalList = "agent.server.url.local.list"
    static let agentServerURLTailscale = "agent.server.url.tailscale"
    static let agentServerURLOpenTunnel = "agent.server.url.openTunnel"
}

enum KeychainError: Error { case unexpectedStatus(OSStatus), encoding }

final class KeychainStoreImpl: KeychainStore {
    private let service: String
    init(service: String = "sa.toa.chat") { self.service = service }

    private func baseQuery(_ key: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: key]
    }

    func set(_ data: Data, for key: String) throws {
        try delete(key)
        var query = baseQuery(key)
        query[kSecValueData as String] = data
        query[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else { throw KeychainError.unexpectedStatus(status) }
    }

    func get(_ key: String) throws -> Data? {
        var query = baseQuery(key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw KeychainError.unexpectedStatus(status) }
        return result as? Data
    }

    func delete(_ key: String) throws {
        let status = SecItemDelete(baseQuery(key) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw KeychainError.unexpectedStatus(status) }
    }
}

extension KeychainStore {
    func setString(_ value: String?, for key: String) throws {
        if let value, let data = value.data(using: .utf8) { try set(data, for: key) }
        else { try delete(key) }
    }
    func getString(_ key: String) throws -> String? {
        guard let data = try get(key) else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
