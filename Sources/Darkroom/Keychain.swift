import DarkroomCore
import Foundation
import Security

/// The user's eBay keys, in the login Keychain. Darkroom never ships or writes keys on its own:
/// they are typed by the user in Settings.
enum Keychain {
    private static let service = "local.darkroom.Darkroom.ebay"

    static func read(_ account: String) -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service,
                                kSecAttrAccount as String: account,
                                kSecReturnData as String: true,
                                kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    @discardableResult
    static func write(_ account: String, _ value: String) -> Bool {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                   kSecAttrService as String: service,
                                   kSecAttrAccount as String: account]
        SecItemDelete(base as CFDictionary)
        guard !value.isEmpty else { return true }
        var add = base
        add[kSecValueData as String] = Data(value.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
    }

    /// Read once (an ad hoc signed rebuild makes macOS ask again for Keychain access), then kept.
    private static var cached: EbayAuth.Keys??

    static var ebayKeys: EbayAuth.Keys? {
        if let c = cached { return c }
        let k = readKeys()
        cached = .some(k)
        return k
    }

    static func reload() { cached = nil }

    private static func readKeys() -> EbayAuth.Keys? {
        guard let id = read("clientID"), let secret = read("clientSecret"), !id.isEmpty, !secret.isEmpty else { return nil }
        return EbayAuth.Keys(clientID: id, clientSecret: secret)
    }
}
