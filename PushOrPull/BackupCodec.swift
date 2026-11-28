import Foundation
import CryptoKit
import CommonCrypto
import Security
import ImageIO

struct BackupArchive: Codable {
    let version: Int
    let createdAt: Date
    let state: Data
    let photos: [String:Data]
}
struct BackupCandidate {
    let archive: BackupArchive
    let records: Int
    let favorites: Int
}
enum BackupFailure: Error { case invalid, password, tooLarge }
enum BackupCodec {
    static let maxSize = 80_000_000
    private struct Envelope: Codable { let version: Int; let salt: Data; let sealed: Data }
    private static func key(_ password: String,salt: Data) throws -> SymmetricKey {
        let bytes = Array(password.utf8)
        guard password.count >= 10,bytes.count <= 1024,salt.count == 32 else { throw BackupFailure.password }
        var derived = [UInt8](repeating:0,count:32)
        let result = bytes.withUnsafeBytes { pass in salt.withUnsafeBytes { saltBytes in
            CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2),pass.baseAddress?.assumingMemoryBound(to:Int8.self),bytes.count,
                saltBytes.baseAddress?.assumingMemoryBound(to:UInt8.self),salt.count,CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),600000,&derived,derived.count)
        } }
        guard result == kCCSuccess else { throw BackupFailure.invalid }
        return SymmetricKey(data:derived)
    }
    static func encrypt(_ archive: BackupArchive,password: String) throws -> Data {
        let data = try JSONEncoder().encode(archive)
        guard data.count <= 50_000_000 else { throw BackupFailure.tooLarge }
        var salt = Data(count:32)
        let result = salt.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault,32,$0.baseAddress!) }
        guard result == errSecSuccess else { throw BackupFailure.invalid }
        let box = try AES.GCM.seal(data,using:key(password,salt:salt),authenticating:Data("PushOrPull.Backup.v1".utf8))
        guard let sealed = box.combined else { throw BackupFailure.invalid }
        return try JSONEncoder().encode(Envelope(version:1,salt:salt,sealed:sealed))
    }
    static func decrypt(_ data: Data,password: String) throws -> BackupArchive {
        guard data.count <= maxSize else { throw BackupFailure.tooLarge }
        let envelope = try JSONDecoder().decode(Envelope.self,from:data)
        guard envelope.version == 1,envelope.salt.count == 32,envelope.sealed.count <= 50_000_100 else { throw BackupFailure.invalid }
        let plaintext = try AES.GCM.open(AES.GCM.SealedBox(combined:envelope.sealed),using:key(password,salt:envelope.salt),authenticating:Data("PushOrPull.Backup.v1".utf8))
        let archive = try JSONDecoder().decode(BackupArchive.self,from:plaintext)
        guard archive.version == 1,archive.state.count <= 10_000_000,archive.photos.count <= 500 else { throw BackupFailure.invalid }
        for (name,photo) in archive.photos {
            guard let uuid = UUID(uuidString:String(name.dropLast(4))),name == uuid.uuidString + ".jpg",photo.count <= 4_000_000,
                  let source = CGImageSourceCreateWithData(photo as CFData,nil),CGImageSourceGetCount(source) == 1,
                  CGImageSourceGetType(source) as String? == "public.jpeg",
                  let properties = CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any],
                  let width = properties[kCGImagePropertyPixelWidth] as? Int,let height = properties[kCGImagePropertyPixelHeight] as? Int,
                  width > 0,height > 0,width <= 4096,height <= 4096 else { throw BackupFailure.invalid }
        }
        return archive
    }
    static func read(_ url: URL) throws -> Data {
        let scoped = url.startAccessingSecurityScopedResource(); defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let file = try FileHandle(forReadingFrom:url); defer { try? file.close() }
        let data = try file.read(upToCount:maxSize+1) ?? Data()
        guard data.count <= maxSize else { throw BackupFailure.tooLarge }
        return data
    }
}
