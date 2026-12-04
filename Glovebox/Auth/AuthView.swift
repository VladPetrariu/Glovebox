import SwiftData
import SwiftUI

struct AuthView: View {
    enum Mode { case signIn, signUp }
    enum Field: Hashable { case name, email, password, confirmation }

    @Environment(Session.self) private var session
    @Environment(\.modelContext) private var context
    @Query private var accounts: [Account]

    @State private var mode: Mode = .signUp
    @State private var name = ""
    @State private var email = ""
    @State private var password = ""
    @State private var confirmation = ""
    @State private var errorMessage: String?
    @State private var isWorking = false
    @FocusState private var focus: Field?

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                header
                fields
                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(.red)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .transition(.opacity)
                }
                VStack(spacing: 14) {
                    Button(action: submit) {
                        if isWorking {
                            ProgressView().tint(.white)
                        } else {
                            Text(mode == .signIn ? "Sign in" : "Create account")
                        }
                    }
                    .buttonStyle(.primaryPill)
                    .disabled(isWorking || !canSubmit)

                    Button(mode == .signIn ? "New here? Create an account" : "Already have an account? Sign in") {
                        withAnimation(.snappy) {
                            mode = mode == .signIn ? .signUp : .signIn
                            errorMessage = nil
                        }
                    }
                    .font(.subheadline.weight(.semibold))
                }
                Label("Your account stays on this iPhone. Glovebox never stores your password, only a salted hash of it.", systemImage: "lock.shield.fill")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 24)
            .padding(.top, 56)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.background.ignoresSafeArea())
        .onAppear { mode = accounts.isEmpty ? .signUp : .signIn }
    }

    private var header: some View {
        VStack(spacing: 14) {
            Image("LogoMark")
                .resizable()
                .frame(width: 88, height: 88)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .shadow(color: .black.opacity(0.12), radius: 12, y: 6)
                .accessibilityHidden(true)
            Text("Glovebox")
                .font(.largeTitle.bold())
            Text(mode == .signIn ? "Welcome back." : "Keep your car running for the long haul.")
                .font(.title3)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    private var fields: some View {
        VStack(spacing: 0) {
            if mode == .signUp {
                TextField("Name", text: $name)
                    .textContentType(.name)
                    .focused($focus, equals: .name)
                    .submitLabel(.next)
                    .onSubmit { focus = .email }
                    .padding(16)
                Divider().padding(.leading, 16)
            }
            TextField("Email", text: $email)
                .textContentType(.emailAddress)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($focus, equals: .email)
                .submitLabel(.next)
                .onSubmit { focus = .password }
                .padding(16)
            Divider().padding(.leading, 16)
            SecureField(mode == .signUp ? "Password (8+ characters)" : "Password", text: $password)
                .textContentType(mode == .signUp ? .newPassword : .password)
                .focused($focus, equals: .password)
                .submitLabel(mode == .signUp ? .next : .go)
                .onSubmit { mode == .signUp ? (focus = .confirmation) : submit() }
                .padding(16)
            if mode == .signUp {
                Divider().padding(.leading, 16)
                SecureField("Confirm password", text: $confirmation)
                    .textContentType(.newPassword)
                    .focused($focus, equals: .confirmation)
                    .submitLabel(.go)
                    .onSubmit(submit)
                    .padding(16)
            }
        }
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
    }

    private var canSubmit: Bool {
        switch mode {
        case .signIn: !email.trimmed.isEmpty && !password.isEmpty
        case .signUp: !name.trimmed.isEmpty && !email.trimmed.isEmpty && !password.isEmpty && !confirmation.isEmpty
        }
    }

    private func submit() {
        guard canSubmit, !isWorking else { return }
        focus = nil
        errorMessage = nil
        isWorking = true
        Task {
            do {
                switch mode {
                case .signIn:
                    try await session.signIn(email: email, password: password, context: context)
                case .signUp:
                    try await session.signUp(name: name, email: email, password: password, confirmation: confirmation, context: context)
                }
            } catch {
                withAnimation { errorMessage = error.localizedDescription }
            }
            isWorking = false
        }
    }
}
