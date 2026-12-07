import Foundation
import Security

struct Keychain {
	let account: String
	private let service: String

	init(account: String, service: String? = nil) {
		self.account = account
		self.service = service ?? Bundle.main.bundleIdentifier ?? "live.sportsball.app"
	}

	private func baseQuery() -> [String: Any] {
		[
			kSecClass as String: kSecClassGenericPassword,
			kSecAttrService as String: service,
			kSecAttrAccount as String: account,
		]
	}

	func save<T: Encodable>(_ value: T) throws {
		let data = try JSONEncoder().encode(value)
		let query = baseQuery()
		SecItemDelete(query as CFDictionary)
		var item = query
		item[kSecValueData as String] = data
		item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
		let status = SecItemAdd(item as CFDictionary, nil)
		guard status == errSecSuccess else {
			throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
		}
	}

	func load<T: Decodable>() -> T? {
		var lookup = baseQuery()
		lookup[kSecReturnData as String] = true
		lookup[kSecMatchLimit as String] = kSecMatchLimitOne
		var result: AnyObject?
		guard SecItemCopyMatching(lookup as CFDictionary, &result) == errSecSuccess,
			let data = result as? Data
		else { return nil }
		return try? JSONDecoder().decode(T.self, from: data)
	}

	func delete() {
		SecItemDelete(baseQuery() as CFDictionary)
	}
}
