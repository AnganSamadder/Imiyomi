import WaniKaniCore

extension AppAuthenticationSession: AuthenticationTransactionPerforming {}

/// The retained sign-in coordinator must not keep a retired native session alive.
@MainActor
final class SessionAuthenticationTransactions: AuthenticationTransactionPerforming {
    private weak var session: AppAuthenticationSession?

    init(session: AppAuthenticationSession) { self.session = session }

    func login(apiKey: String) -> AuthenticationTransactionResult {
        session?.login(apiKey: apiKey) ?? .failed(.credentialRead)
    }

    func logout() -> AuthenticationTransactionResult {
        session?.logout() ?? .failed(.accountClear)
    }

    func clearTransactionFailure() { session?.clearTransactionFailure() }
}
