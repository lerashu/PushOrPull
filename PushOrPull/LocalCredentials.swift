import Foundation
import Security
import CommonCrypto

struct DeviceCredential: Codable {
    let name: String
    let email: String
    let salt: Data
    let verifier: Data
    var signedIn = true
    var failures = 0
    var blockedUntil: Date?
    var valid: Bool { CredentialCodec.validName(name) && CredentialCodec.validEmail(email) && salt.count == 32 && verifier.count == 32 && (0...5).contains(failures) && (blockedUntil == nil || blockedUntil!.timeIntervalSince1970.isFinite) }
}
enum CredentialCodec {
    enum Failure: Error { case invalid, storage }
    static func email(_ value: String) -> String { value.trimmingCharacters(in:.whitespacesAndNewlines).lowercased() }
    static func validName(_ value: String) -> Bool { (2...80).contains(value.trimmingCharacters(in:.whitespacesAndNewlines).count) && !value.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) } }
    static func validEmail(_ value: String) -> Bool {
        guard value.count <= 254, !value.contains(where:{ $0.isWhitespace }), !value.unicodeScalars.contains(where:{ CharacterSet.controlCharacters.contains($0) }) else { return false }
        let parts = value.split(separator:"@",omittingEmptySubsequences:false)
        return parts.count == 2 && !parts[0].isEmpty && parts[1].contains(".") && !parts[1].hasPrefix(".") && !parts[1].hasSuffix(".")
    }
    static func validPassword(_ value: String) -> Bool { (10...128).contains(value.count) && value.utf8.count <= 512 }
    static func derive(_ password: String,salt: Data) throws -> Data {
        guard validPassword(password),salt.count == 32 else { throw Failure.invalid }
        let bytes = Array(password.utf8)
        var output = [UInt8](repeating:0,count:32)
        let status = bytes.withUnsafeBytes { pass in salt.withUnsafeBytes { saltBytes in
            CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2),pass.baseAddress!.assumingMemoryBound(to:Int8.self),bytes.count,saltBytes.baseAddress!.assumingMemoryBound(to:UInt8.self),salt.count,CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),600000,&output,32)
        } }
        guard status == kCCSuccess else { throw Failure.invalid }; return Data(output)
    }
    static func make(name: String,email: String,password: String) throws -> DeviceCredential {
        let name = name.trimmingCharacters(in:.whitespacesAndNewlines),email = self.email(email)
        guard validName(name),validEmail(email),validPassword(password) else { throw Failure.invalid }
        var salt = Data(count:32)
        let status = salt.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault,32,$0.baseAddress!) }
        guard status == errSecSuccess else { throw Failure.storage }
        return DeviceCredential(name:name,email:email,salt:salt,verifier:try derive(password,salt:salt))
    }
    static func verify(_ password: String,record: DeviceCredential) throws -> Bool {
        guard record.valid else { throw Failure.invalid }
        let candidate = try derive(password,salt:record.salt)
        return zip(candidate,record.verifier).reduce(UInt8(0)) { $0 | ($1.0 ^ $1.1) } == 0
    }
}
enum DeviceCredentialStore {
    private static var query: [String:Any] { [kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:"com.pushorpull.local-account.v1",kSecAttrAccount as String:"device-profile",kSecAttrSynchronizable as String:false] }
    static func read() throws -> DeviceCredential? {
        var options = query;options[kSecReturnData as String] = true;options[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(options as CFDictionary,&result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess,let data = result as? Data,data.count <= 8192 else { throw CredentialCodec.Failure.storage }
        let record = try JSONDecoder().decode(DeviceCredential.self,from:data)
        guard record.valid else { throw CredentialCodec.Failure.invalid };return record
    }
    static func write(_ record: DeviceCredential,create: Bool) throws {
        guard record.valid else { throw CredentialCodec.Failure.invalid }
        let data = try JSONEncoder().encode(record)
        let status: OSStatus
        if create {
            var options = query;options[kSecValueData as String] = data;options[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            status = SecItemAdd(options as CFDictionary,nil)
        } else { status = SecItemUpdate(query as CFDictionary,[kSecValueData as String:data] as CFDictionary) }
        guard status == errSecSuccess else { throw CredentialCodec.Failure.storage }
    }
    static func delete() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw CredentialCodec.Failure.storage }
    }
}
