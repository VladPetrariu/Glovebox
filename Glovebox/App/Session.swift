import Foundation
import Observation
import SwiftData

/// Who is signed in. Accounts live only on this device: the password itself is never stored,
/// only a salted PBKDF2 hash of it (see `PasswordHasher`).
@MainActor
@Observable
final class Session {
    private(set) var currentEmail: String?
    private(set) var currentName = ""

    private let defaults: UserDefaults
    private static let emailKey = "glovebox.signedInEmail"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        currentEmail = defaults.string(forKey: Self.emailKey)
    }

    /// Called at launch: reloads the signed-in account, or signs out if it no longer exists.
    func restore(using context: ModelContext) {
        guard let email = currentEmail else { return }
        if let account = try? Self.account(email: email, in: context) {
            currentName = account.name
        } else {
            signOut()
        }
    }

    func signUp(name: String, email: String, password: String, confirmation: String, context: ModelContext) async throws {
        let name = name.trimmed
        let email = Self.normalize(email)
        guard !name.isEmpty else { throw AuthError.missingName }
        guard Self.isValidEmail(email) else { throw AuthError.invalidEmail }
        guard password.count >= 8 else { throw AuthError.weakPassword }
        guard password == confirmation else { throw AuthError.passwordsDontMatch }
        guard try Self.account(email: email, in: context) == nil else { throw AuthError.emailTaken }

        let salt = PasswordHasher.makeSalt()
        let iterations = PasswordHasher.defaultIterations
        // PBKDF2 is slow on purpose, so keep it off the main thread.
        let hash = await Task.detached(priority: .userInitiated) {
            PasswordHasher.hash(password, salt: salt, iterations: iterations)
        }.value

        let account = Account(email: email, name: name, passwordHash: hash, salt: salt, iterations: iterations)
        context.insert(account)
        try context.save()
        finishSignIn(account)
    }

    func signIn(email: String, password: String, context: ModelContext) async throws {
        let email = Self.normalize(email)
        guard let account = try Self.account(email: email, in: context) else { throw AuthError.wrongCredentials }
        let salt = account.salt
        let expected = account.passwordHash
        let iterations = account.iterations
        let matches = await Task.detached(priority: .userInitiated) {
            PasswordHasher.verify(password, salt: salt, iterations: iterations, expected: expected)
        }.value
        guard matches else { throw AuthError.wrongCredentials }
        finishSignIn(account)
    }

    func signOut() {
        currentEmail = nil
        currentName = ""
        defaults.removeObject(forKey: Self.emailKey)
    }

    private func finishSignIn(_ account: Account) {
        currentEmail = account.email
        currentName = account.name
        defaults.set(account.email, forKey: Self.emailKey)
    }

    static func normalize(_ email: String) -> String {
        email.trimmed.lowercased()
    }

    static func isValidEmail(_ email: String) -> Bool {
        email.range(of: #"^[^@\s]+@[^@\s]+\.[^@\s]{2,}$"#, options: .regularExpression) != nil
    }

    private static func account(email: String, in context: ModelContext) throws -> Account? {
        var descriptor = FetchDescriptor<Account>(predicate: #Predicate<Account> { $0.email == email })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }
}

enum AuthError: LocalizedError, Equatable {
    case missingName, invalidEmail, weakPassword, passwordsDontMatch, emailTaken, wrongCredentials

    var errorDescription: String? {
        switch self {
        case .missingName: "Add your name so Glovebox knows what to call you."
        case .invalidEmail: "That email address doesn't look right."
        case .weakPassword: "Use at least 8 characters for your password."
        case .passwordsDontMatch: "The two passwords don't match."
        case .emailTaken: "There's already an account with that email on this iPhone. Try signing in."
        case .wrongCredentials: "That email and password don't match an account on this iPhone."
        }
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
