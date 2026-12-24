import Foundation
import LocalAuthentication
import Security

/// The login password of the Mac, to unlock it at the start of a Mac screen session.
/// It is in the Keychain of this iPhone only, behind Face ID. It is not in a backup, and it is lost when Face ID is set up again. It is never in a log.
enum MacPassword {
    private static let query: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: "dev.duong.wingdee.mac-password", kSecAttrAccount: "mac"]
    /// A read of the Keychain item asks for Face ID, so this flag says if there is one.
    static var saved: Bool { UserDefaults.standard.bool(forKey: "macPasswordSaved") }

    static func save(_ password: String) -> Bool {
        remove()
        guard !password.isEmpty,
              let access = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly, .biometryCurrentSet, nil) else { return false }
        var item = query
        item[kSecValueData] = Data(password.utf8)
        item[kSecAttrAccessControl] = access
        let ok = SecItemAdd(item as CFDictionary, nil) == errSecSuccess
        UserDefaults.standard.set(ok, forKey: "macPasswordSaved")
        return ok
    }

    static func remove() {
        SecItemDelete(query as CFDictionary)
        UserDefaults.standard.set(false, forKey: "macPasswordSaved")
    }

    /// Asks for Face ID. Nil: the person said no, or Face ID was set up again and the item is gone.
    static func read(mac: String) async -> String? {
        await Task.detached {
            let context = LAContext()
            context.localizedReason = "Unlock \(mac)"
            var item = query
            item[kSecReturnData] = true
            item[kSecUseAuthenticationContext] = context
            var out: CFTypeRef?
            let status = SecItemCopyMatching(item as CFDictionary, &out)
            if status == errSecItemNotFound { UserDefaults.standard.set(false, forKey: "macPasswordSaved") }
            guard status == errSecSuccess, let data = out as? Data else { return nil }
            return String(data: data, encoding: .utf8)
        }.value
    }
}
