import Foundation
import Security

final class KeychainService {
    static let shared = KeychainService()
    private let service = "com.olivia.gdrivemanager.vault"
    private let accountsKey = "drive_accounts_v1"
    private let clientIdKey = "google_oauth_client_id"

    private init() {}

    func saveAccounts(_ accounts: [DriveAccount]) {
        guard let data = try? JSONEncoder().encode(accounts) else { return }
        saveData(data, forKey: accountsKey)
    }

    func loadAccounts() -> [DriveAccount] {
        guard let data = loadData(forKey: accountsKey),
              let accounts = try? JSONDecoder().decode([DriveAccount].self, from: data) else {
            return []
        }
        return accounts
    }

    func saveDefaultClientId(_ clientId: String) {
        if let data = clientId.data(using: .utf8) {
            saveData(data, forKey: clientIdKey)
        }
    }

    func loadDefaultClientId() -> String {
        guard let data = loadData(forKey: clientIdKey),
              let str = String(data: data, encoding: .utf8) else {
            return ""
        }
        return str
    }

    private func saveData(_ data: Data, forKey key: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
        SecItemDelete(query as CFDictionary)

        var attributes = query
        attributes[kSecValueData as String] = data
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(attributes as CFDictionary, nil)
    }

    private func loadData(forKey key: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess else { return nil }
        return result as? Data
    }
}
