import Foundation
@main struct LocalAuthChecks {
    static func main() throws {
        precondition(CredentialCodec.email("  User@Example.com \n") == "user@example.com")
        precondition(CredentialCodec.validName("Rəşad") && !CredentialCodec.validName("\n") && !CredentialCodec.validName("A\nB"))
        precondition(CredentialCodec.validEmail("user@example.com") && !CredentialCodec.validEmail("user@@example.com") && !CredentialCodec.validEmail("a b@example.com") && !CredentialCodec.validEmail("a@example."))
        precondition(!CredentialCodec.validPassword("short") && !CredentialCodec.validPassword(String(repeating:"a",count:129)))
        let password = "Device-only-password-42"
        let first = try CredentialCodec.make(name:"User",email:" User@Example.com ",password:password)
        let second = try CredentialCodec.make(name:"User",email:"user@example.com",password:password)
        precondition(first.valid && first.email == "user@example.com" && first.salt != second.salt && first.verifier != second.verifier)
        let correct = try CredentialCodec.verify(password,record:first)
        let incorrect = try CredentialCodec.verify("Different-password-42",record:first)
        precondition(correct && !incorrect)
        let encoded = try JSONEncoder().encode(first)
        precondition(!String(decoding:encoded,as:UTF8.self).contains(password))
        let decoded = try JSONDecoder().decode(DeviceCredential.self,from:encoded)
        precondition(decoded.valid && decoded.verifier == first.verifier && decoded.signedIn)
        print("PASS: local account input limits, email normalization, random salt, password verification, wrong-password rejection and no plaintext password in record")
    }
}
