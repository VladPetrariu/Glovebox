import Foundation
import SwiftData

/// A local account. Only the salted hash of the password is kept.
@Model
final class Account {
    @Attribute(.unique) var email: String
    var name: String
    var passwordHash: Data
    var salt: Data
    var iterations: Int
    var createdAt: Date

    init(email: String, name: String, passwordHash: Data, salt: Data, iterations: Int, createdAt: Date = .now) {
        self.email = email
        self.name = name
        self.passwordHash = passwordHash
        self.salt = salt
        self.iterations = iterations
        self.createdAt = createdAt
    }
}
