import CommonCrypto
import Foundation
import Security

/// Passwords are never stored. Glovebox keeps a random 16-byte salt and a PBKDF2-HMAC-SHA256 hash,
/// and compares hashes in constant time so a wrong guess takes as long as a near miss.
enum PasswordHasher {
    /// OWASP's recommended work factor for PBKDF2-HMAC-SHA256 (2023 guidance).
    static let defaultIterations = 600_000
    static let keyLength = 32

    static func makeSalt(byteCount: Int = 16) -> Data {
        var bytes = [UInt8](repeating: 0, count: byteCount)
        let status = SecRandomCopyBytes(kSecRandomDefault, byteCount, &bytes)
        precondition(status == errSecSuccess, "The system random number generator failed")
        return Data(bytes)
    }

    static func hash(_ password: String, salt: Data, iterations: Int = defaultIterations) -> Data {
        let saltBytes = [UInt8](salt)
        var derived = [UInt8](repeating: 0, count: keyLength)
        let status = CCKeyDerivationPBKDF(
            CCPBKDFAlgorithm(kCCPBKDF2),
            password, password.utf8.count,
            saltBytes, saltBytes.count,
            CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
            UInt32(iterations),
            &derived, keyLength
        )
        precondition(Int(status) == kCCSuccess, "PBKDF2 failed with status \(status)")
        return Data(derived)
    }

    static func verify(_ password: String, salt: Data, iterations: Int, expected: Data) -> Bool {
        constantTimeEquals(hash(password, salt: salt, iterations: iterations), expected)
    }

    static func constantTimeEquals(_ a: Data, _ b: Data) -> Bool {
        guard a.count == b.count else { return false }
        var difference: UInt8 = 0
        for (x, y) in zip(a, b) { difference |= x ^ y }
        return difference == 0
    }
}
