import CryptoKit
import Foundation
import Security

/// What the QR code on the Mac carries: wingdee://pair?name=<mac name>&key=<base64url of 32 bytes>
public struct PairingLink: Equatable {
    public var name: String
    public var key: Data

    public init(name: String, key: Data) { self.name = name; self.key = key }

    public static func newKey() -> Data {
        var bytes = [UInt8](repeating: 0, count: 32)
        precondition(SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess)
        return Data(bytes)
    }

    /// Six characters to compare by eye on the phone and the Mac. The name in a link proves nothing; this does.
    public var fingerprint: String {
        let hex = SHA256.hash(data: key).prefix(3).map { String(format: "%02X", $0) }.joined()
        return "\(hex.prefix(3)) \(hex.suffix(3))"
    }

    public var url: URL {
        var parts = URLComponents()
        parts.scheme = "wingdee"
        parts.host = "pair"
        let key64 = key.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
        parts.queryItems = [URLQueryItem(name: "name", value: name), URLQueryItem(name: "key", value: key64)]
        return parts.url!
    }

    public init?(_ text: String) {
        guard let parts = URLComponents(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              parts.scheme == "wingdee", parts.host == "pair",
              let key64 = parts.queryItems?.first(where: { $0.name == "key" })?.value,
              let key = Data(base64Encoded: key64.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")),
              key.count == 32
        else { return nil }
        self.key = key
        // Anyone can write a link. Keep the name short and plain so it cannot imitate other text on screen.
        let raw = parts.queryItems?.first(where: { $0.name == "name" })?.value ?? ""
        let plain = String(raw.unicodeScalars.filter {
            CharacterSet.alphanumerics.contains($0) || " -_.'’()".unicodeScalars.contains($0)
        }.prefix(40)).trimmingCharacters(in: .whitespaces)
        self.name = plain.isEmpty ? "Mac" : plain
    }
}

/// One generic-password item per account.
public enum Keychain {
    static let service = "dev.duong.wingdee"

    public static func load(_ account: String) -> Data? {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account,
            kSecReturnData: true,
        ]
        var out: CFTypeRef?
        return SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess ? out as? Data : nil
    }

    /// Nil deletes the item. False means the Keychain refused the new value.
    public static func save(_ data: Data?, account: String) -> Bool {
        let query: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account]
        guard let data else {
            let status = SecItemDelete(query as CFDictionary)
            return status == errSecSuccess || status == errSecItemNotFound
        }
        if SecItemUpdate(query as CFDictionary, [kSecValueData: data] as CFDictionary) == errSecSuccess { return true }
        // No item, or the update failed. Remove the old value so a replaced key cannot come back, then add.
        SecItemDelete(query as CFDictionary)
        var item = query
        item[kSecValueData] = data
        item[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlock
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }
}
