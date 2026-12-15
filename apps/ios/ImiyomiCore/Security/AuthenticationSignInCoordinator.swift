import Combine
import Foundation

/// Verifies token drafts and coordinates recoverable local authentication transactions.
/// Keep one instance across screen presentations so server retry deadlines remain effective.
@MainActor
public final class AuthenticationSignInCoordinator: ObservableObject {
    /// Drains account effects, then invokes the synchronous transaction in the awaiting task.
    /// The transaction is one-shot and expires when the boundary returns. A blocked
    /// boundary may return nil without invoking it; never detach its cancellation context.
    public typealias LocalTransactionBoundary = @MainActor (
        @escaping @MainActor () -> AuthenticationTransactionResult?
    ) async -> AuthenticationTransactionResult?

    @Published public private(set) var draft = AuthenticationTokenDraftState()
    @Published public private(set) var isSubmitting = false
    @Published public private(set) var recoveryPresentation: AuthenticationRecoveryPresentation?
    @Published private var verifiedReplacementRevision: Int?
    @Published public private(set) var blockedBySavedWork = false
    public var needsReplacementConfirmation: Bool { verifiedReplacementRevision != nil }
    private let validator: any APITokenValidating
    private let transactions: any AuthenticationTransactionPerforming
    private let accountRevision: @MainActor () -> Int
    private let now: @MainActor () -> Date
    private let recovery = AuthenticationRecoveryViewModel()
    private var retryGate = AuthenticationTokenVerificationRetryGate()
    private var attempt: UUID?
    private var recoveryRevision: Int?
    private var recoveryIdentity: UUID?
    private var recoveryDisposition: AuthenticationLoginDisposition?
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
        blockedBySavedWork = false
        discardStaleRecovery()
        recovery.discardLoginRecoveryIfDraftChanged(using: transactions)
        publishRecovery()
    }

    /// Verifies before committing. The caller owns and cancels the awaiting task.
    @discardableResult
    public func submit() async -> AuthenticationTransactionResult? {
        await submit(using: { transaction in transaction() })
    }

    /// Verifies first, then allows the owner to drain effects before the guarded local commit.
    @discardableResult
    public func submit(using boundary: LocalTransactionBoundary) async -> AuthenticationTransactionResult? {
        guard attempt == nil, !Task.isCancelled, allowsSubmission(at: now()) else { return nil }
        cancelRecovery()
        blockedBySavedWork = false
        guard let token = draft.prepareForSubmission() else { return nil }
        let identity = UUID()
        let revision = accountRevision()
        attempt = identity
        isSubmitting = true
        defer {
            if attempt == identity {
                attempt = nil
                isSubmitting = false
            }
        }
        do {
            try await validator.validate(apiToken: token)
            guard attempt == identity, revision == accountRevision(), !Task.isCancelled else { return nil }
            retryGate.clear()
            let disposition = transactions.loginDisposition(for: token)
            switch disposition {
            case .confirmReplacement:
                verifiedReplacementRevision = revision
                return nil
            case .unavailable, .unfinishedWork:
                blockLogin(disposition)
                return nil
            case .unchanged:
                // Do not retire a running review session for an unchanged token.
                return await commitLogin(token, expecting: disposition, identity: identity,
                                         revision: revision, using: { $0() })
            case .connect:
                return await commitLogin(token, expecting: disposition, identity: identity,
                                         revision: revision, using: boundary)
            }
        } catch {
            guard attempt == identity, revision == accountRevision(), !Task.isCancelled,
                  !(error is CancellationError) else { return nil }
            let presentation = AuthenticationTokenVerificationFailurePresentation(error: error)
            retryGate.record(presentation: presentation, at: now())
            draft.recordVerificationError(presentation.message)
            return nil
        }
    }

    /// Confirmation belongs only to this verified, unedited draft and account.
    /// Never hold the review drain open while the user is deciding.
    @discardableResult
    public func confirmReplacement(using boundary: LocalTransactionBoundary) async -> AuthenticationTransactionResult? {
        guard let revision = verifiedReplacementRevision else { return nil }
        verifiedReplacementRevision = nil
        guard revision == accountRevision(), !Task.isCancelled,
              let token = draft.prepareForSubmission() else {
            draft.reset()
            return nil
        }
        let identity = UUID()
        attempt = identity
        isSubmitting = true
        defer { if attempt == identity { invalidateVerification() } }
        return await commitLogin(token, expecting: .confirmReplacement, identity: identity,
                                 revision: revision, using: boundary)
    }

    private func commitLogin(_ token: String, expecting disposition: AuthenticationLoginDisposition,
                             identity: UUID, revision: Int, using boundary: LocalTransactionBoundary)
        async -> AuthenticationTransactionResult? {
        await performLocalTransaction(using: boundary, identity: identity, revision: revision) { [self] in
            let current = transactions.loginDisposition(for: token)
            guard current == disposition else {
                blockLogin(current)
                return nil
            }
            isCommitting = true
            defer { isCommitting = false }
            let result = transactions.login(apiKey: token)
            recovery.record(result: result, intent: .login(apiToken: token))
            recoveryDisposition = disposition
            return finish(result)
        }
    }

    private func blockLogin(_ disposition: AuthenticationLoginDisposition) {
        cancelRecovery()
        blockedBySavedWork = disposition == .unfinishedWork
        draft.recordVerificationError(blockedBySavedWork
            ? """
                Saved work needs attention. Finish your lesson or review and check pending changes \
                before connecting a different token. Your saved work is still here.
                """
            : """
                Imiyomi couldn’t confirm the current session. Keep this account and try again after \
                unlocking your device.
                """)
    }

    /// Retries only the retained local transaction, provided its account revision still matches.
    @discardableResult
    public func retryTransaction() -> AuthenticationTransactionResult? {
        discardStaleRecovery()
        guard recoveryPresentation != nil else { return nil }
        invalidateVerification()
        if let token = recovery.retainedLoginToken {
            let current = transactions.loginDisposition(for: token)
            guard current == recoveryDisposition else {
                blockLogin(current)
                return nil
            }
        }
        isCommitting = true
        defer { isCommitting = false }
        guard let result = recovery.retry(using: transactions) else { return nil }
        return finish(result)
    }

    /// Drains before retrying the same retained intent; replacement recovery cannot be consumed.
    @discardableResult
    public func retryTransaction(using boundary: LocalTransactionBoundary) async -> AuthenticationTransactionResult? {
        discardStaleRecovery()
        guard let recoveryIdentity, recoveryPresentation != nil, !Task.isCancelled else { return nil }
        invalidateVerification()
        let identity = UUID()
        let revision = accountRevision()
        attempt = identity
        defer {
            if attempt == identity { invalidateVerification() }
        }
        return await performLocalTransaction(using: boundary, identity: identity, revision: revision) { [self] in
            guard self.recoveryIdentity == recoveryIdentity else { return nil }
            return retryTransaction()
        }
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

    /// Drains before signing out, provided cancellation or another account operation has not intervened.
    @discardableResult
    public func signOut(using boundary: LocalTransactionBoundary) async -> AuthenticationTransactionResult? {
        guard !Task.isCancelled else { return nil }
        invalidateVerification()
        draft.clearVerificationError()
        let identity = UUID()
        let revision = accountRevision()
        attempt = identity
        defer {
            if attempt == identity { invalidateVerification() }
        }
        return await performLocalTransaction(using: boundary, identity: identity, revision: revision) { [self] in
            signOut()
        }
    }

    /// Called after the owner advances its revision and clears account-scoped work.
    /// Own synchronous cleanup must not erase the transaction whose result is being recorded.
    public func accountDidChange() {
        invalidateVerification()
        blockedBySavedWork = false
        guard !isCommitting else { return }
        draft.reset()
        discardStaleRecovery()
    }

    /// Clears the failed draft while retaining any server retry deadline.
    public func cancelVerification() {
        invalidateVerification()
        blockedBySavedWork = false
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
        // A local sample must not replace a pending cleanup retry.
        !isSubmitting && !needsReplacementConfirmation && retryGate.allowsSubmission(at: date)
            && (recoveryPresentation == nil || !draft.isSampleKey)
    }

    /// Returns the current button title, including the source retry countdown.
    public func actionTitle(at date: Date) -> String {
        isSubmitting ? "Connecting..." : retryGate.actionTitle(at: date)
    }

    /// Returns fixed redacted verification copy, updated for the retry countdown.
    public func failureMessage(at date: Date) -> String? {
        draft.verificationError.map { retryGate.failureMessage(defaultMessage: $0, at: date) }
    }

    private func performLocalTransaction(
        using boundary: LocalTransactionBoundary,
        identity: UUID,
        revision: Int,
        transaction: @escaping @MainActor () -> AuthenticationTransactionResult?
    ) async -> AuthenticationTransactionResult? {
        var mayCommit = true
        var committedResult: AuthenticationTransactionResult?
        defer { mayCommit = false }
        _ = await boundary { [self] in
            guard mayCommit, attempt == identity, revision == accountRevision(), !Task.isCancelled else { return nil }
            // No suspension is permitted between this guard and the local transaction.
            mayCommit = false
            committedResult = transaction()
            return committedResult
        }
        // Report the actual local result even if a boundary invokes twice or discards its return value.
        return committedResult
    }

    private func invalidateVerification() {
        verifiedReplacementRevision = nil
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
        if recoveryPresentation == nil {
            recoveryDisposition = nil
            recoveryRevision = nil
            recoveryIdentity = nil
        }
    }

    private func finish(_ result: AuthenticationTransactionResult) -> AuthenticationTransactionResult {
        // Cleanup may have changed revision or invalidated this attempt. Its own result still applies.
        recoveryRevision = accountRevision()
        recoveryIdentity = UUID()
        publishRecovery()
        switch result {
        case .authenticated, .signedOut: draft.reset()
        case .failed: break
        }
        return result
    }
}
