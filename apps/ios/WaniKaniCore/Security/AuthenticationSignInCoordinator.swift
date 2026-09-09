import Combine
import Foundation

/// Verifies token drafts and coordinates recoverable local authentication transactions.
/// Keep one instance across screen presentations so server retry deadlines remain effective.
@MainActor
public final class AuthenticationSignInCoordinator: ObservableObject {
    @Published public private(set) var draft = AuthenticationTokenDraftState()
    @Published public private(set) var isSubmitting = false
    @Published public private(set) var recoveryPresentation: AuthenticationRecoveryPresentation?
    private let validator: any APITokenValidating
    private let transactions: any AuthenticationTransactionPerforming
    private let accountRevision: @MainActor () -> Int
    private let now: @MainActor () -> Date
    private let recovery = AuthenticationRecoveryViewModel()
    private var retryGate = AuthenticationTokenVerificationRetryGate()
    private var attempt: UUID?
    private var recoveryRevision: Int?
    private var isCommitting = false

    /// Requires explicit verification, transaction and account-generation dependencies.
    public init(
        validator: any APITokenValidating,
        transactions: any AuthenticationTransactionPerforming,
        accountRevision: @escaping @MainActor () -> Int,
        now: @escaping @MainActor () -> Date = { Date() }
    ) {
        self.validator = validator
        self.transactions = transactions
        self.accountRevision = accountRevision
        self.now = now
    }

    /// Changes the draft and discards a login retry that belongs to its previous value.
    public func replaceToken(with token: String) {
        guard draft.replaceToken(with: token) else { return }
        invalidateVerification()
        discardStaleRecovery()
        recovery.discardLoginRecoveryIfDraftChanged(using: transactions)
        publishRecovery()
    }

    /// Verifies before committing. The caller owns and cancels the awaiting task.
    @discardableResult
    public func submit() async -> AuthenticationTransactionResult? {
        guard !isSubmitting, retryGate.allowsSubmission(at: now()), !Task.isCancelled else { return nil }
        cancelRecovery()
        guard let token = draft.prepareForSubmission() else { return nil }
        let identity = UUID()
        let revision = accountRevision()
        attempt = identity
        isSubmitting = true
        defer {
            if attempt == identity { invalidateVerification() }
        }
        do {
            try await validator.validate(apiToken: token)
            guard attempt == identity, revision == accountRevision(), !Task.isCancelled else { return nil }
            retryGate.clear()
            // No suspension is permitted between this guard and the local transaction.
            isCommitting = true
            defer { isCommitting = false }
            let result = transactions.login(apiKey: token)
            recovery.record(result: result, intent: .login(apiToken: token))
            return finish(result)
        } catch {
            guard attempt == identity, revision == accountRevision(), !Task.isCancelled,
                  !(error is CancellationError) else { return nil }
            let presentation = AuthenticationTokenVerificationFailurePresentation(error: error)
            retryGate.record(presentation: presentation, at: now())
            draft.recordVerificationError(presentation.message)
            return nil
        }
    }

    /// Retries only the retained local transaction, provided its account revision still matches.
    @discardableResult
    public func retryTransaction() -> AuthenticationTransactionResult? {
        discardStaleRecovery()
        guard recoveryPresentation != nil else { return nil }
        isCommitting = true
        defer { isCommitting = false }
        guard let result = recovery.retry(using: transactions) else { return nil }
        return finish(result)
    }

    /// Invalidates pending verification before attempting the synchronous sign-out transaction.
    @discardableResult
    public func signOut() -> AuthenticationTransactionResult {
        invalidateVerification()
        draft.clearVerificationError()
        isCommitting = true
        defer { isCommitting = false }
        let result = transactions.logout()
        recovery.record(result: result, intent: .logout)
        return finish(result)
    }

    /// Called after the owner advances its revision and clears account-scoped work.
    /// Own synchronous cleanup must not erase the transaction whose result is being recorded.
    public func accountDidChange() {
        invalidateVerification()
        guard !isCommitting else { return }
        draft.reset()
        discardStaleRecovery()
    }

    /// Clears the failed draft while retaining any server retry deadline.
    public func cancelVerification() {
        invalidateVerification()
        draft.reset()
    }

    /// Discards local retry state without clearing a newer account's transaction failure.
    public func cancelRecovery() {
        discardStaleRecovery()
        if recoveryPresentation != nil { recovery.cancel(using: transactions) }
        publishRecovery()
    }

    /// Clears secrets on screen dismissal; the owner retains this instance and its retry deadline.
    public func dismiss() {
        cancelVerification()
        cancelRecovery()
    }

    /// Returns whether the draft may begin verification at the supplied presentation time.
    public func allowsSubmission(at date: Date) -> Bool {
        !isSubmitting && retryGate.allowsSubmission(at: date)
    }

    /// Returns the current button title, including the source retry countdown.
    public func actionTitle(at date: Date) -> String {
        isSubmitting ? "Connecting..." : retryGate.actionTitle(at: date)
    }

    /// Returns fixed redacted verification copy, updated for the retry countdown.
    public func failureMessage(at date: Date) -> String? {
        draft.verificationError.map { retryGate.failureMessage(defaultMessage: $0, at: date) }
    }

    private func invalidateVerification() {
        attempt = nil
        isSubmitting = false
    }

    private func discardStaleRecovery() {
        guard let recoveryRevision, recoveryRevision != accountRevision() else { return }
        recovery.discard()
        publishRecovery()
    }

    private func publishRecovery() {
        recoveryPresentation = recovery.presentation
        if recoveryPresentation == nil { recoveryRevision = nil }
    }

    private func finish(_ result: AuthenticationTransactionResult) -> AuthenticationTransactionResult {
        // Cleanup may have changed revision or invalidated this attempt. Its own result still applies.
        recoveryRevision = accountRevision()
        publishRecovery()
        switch result {
        case .authenticated, .signedOut: draft.reset()
        case .failed: break
        }
        return result
    }
}
