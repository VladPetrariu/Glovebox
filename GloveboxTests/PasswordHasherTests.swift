import Foundation
import Testing
@testable import Glovebox

@Suite("Password hashing")
struct PasswordHasherTests {
    /// Published PBKDF2-HMAC-SHA256 test vectors (32-byte keys), checked against Python's hashlib.
    @Test func matchesKnownVectors() {
        let vectors: [(password: String, salt: String, iterations: Int, hex: String)] = [
            ("password", "salt", 1, "120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b"),
            ("password", "salt", 2, "ae4d0c95af6b46d32d0adff928f06dd02a303f8ef3c251dfd6e2d85a95474c43"),
            ("password", "salt", 4096, "c5e478d59288c841aa530db6845c4c8d962893a001ce4e11a4963873aa98134a"),
            ("passwordPASSWORDpassword", "saltSALTsaltSALTsaltSALTsaltSALTsalt", 4096,
             "348c89dbcbd32b2f32d814b8116e84cf2b17347ebc1800181c4e2a1fb8dd53e1"),
        ]
        for vector in vectors {
            let hash = PasswordHasher.hash(vector.password, salt: Data(vector.salt.utf8), iterations: vector.iterations)
            #expect(hex(hash) == vector.hex, "\(vector.password), \(vector.iterations) iterations")
        }
    }

    @Test func verifiesTheRightPasswordOnly() {
        let salt = PasswordHasher.makeSalt()
        let stored = PasswordHasher.hash("correct horse battery", salt: salt, iterations: 1_000)

        #expect(PasswordHasher.verify("correct horse battery", salt: salt, iterations: 1_000, expected: stored))
        #expect(!PasswordHasher.verify("correct horse batter", salt: salt, iterations: 1_000, expected: stored))
        #expect(!PasswordHasher.verify("Correct horse battery", salt: salt, iterations: 1_000, expected: stored))
        // The same password with another salt or work factor gives a different hash.
        #expect(!PasswordHasher.verify("correct horse battery", salt: PasswordHasher.makeSalt(), iterations: 1_000, expected: stored))
        #expect(!PasswordHasher.verify("correct horse battery", salt: salt, iterations: 1_001, expected: stored))
    }

    @Test func worksAtTheDefaultWorkFactor() {
        #expect(PasswordHasher.defaultIterations >= 600_000)
        let salt = PasswordHasher.makeSalt()
        let stored = PasswordHasher.hash("glovebox", salt: salt)
        #expect(stored.count == PasswordHasher.keyLength)
        #expect(PasswordHasher.verify("glovebox", salt: salt, iterations: PasswordHasher.defaultIterations, expected: stored))
    }

    @Test func saltsAreRandom() {
        let salts = (0..<20).map { _ in PasswordHasher.makeSalt() }
        #expect(salts.allSatisfy { $0.count == 16 })
        #expect(Set(salts).count == salts.count)
    }

    @Test func comparesHashesOfDifferentLengthsAsUnequal() {
        #expect(PasswordHasher.constantTimeEquals(Data([1, 2, 3]), Data([1, 2, 3])))
        #expect(!PasswordHasher.constantTimeEquals(Data([1, 2, 3]), Data([1, 2, 4])))
        #expect(!PasswordHasher.constantTimeEquals(Data([1, 2, 3]), Data([1, 2])))
    }

    private func hex(_ data: Data) -> String {
        data.map { String(format: "%02x", $0) }.joined()
    }
}
