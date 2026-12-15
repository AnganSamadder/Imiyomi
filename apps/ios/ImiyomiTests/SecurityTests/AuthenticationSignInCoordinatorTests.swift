import Foundation
import Testing
@testable import WaniKaniCore

@MainActor
struct AuthenticationSignInCoordinatorTests {
    @Test(arguments: [AuthenticationLoginDisposition.connect, .confirmReplacement, .unfinishedWork])
    func localSampleNeverInvokesValidationOrAccountTransition(_ disposition: AuthenticationLoginDisposition) async {
        let transactions = Transactions()
        transactions.disposition = disposition
        let validator = CountingValidator()
        let coordinator = AuthenticationSignInCoordinator(
            validator: validator, transactions: transactions, accountRevision: { 0 }
        )
        coordinator.replaceToken(with: "imiyomi-demo")
        let result = await coordinator.submit { _ in
            Issue.record("The sample must never start a local account transition.")
            return nil
        }
        #expect(result == nil)
        #expect(await validator.count == 0)
        #expect(transactions.loginTokens.isEmpty)
        #expect(transactions.logoutCount == 0)
        #expect(!coordinator.needsReplacementConfirmation)
        #expect(coordinator.draft.token.isEmpty)
        #expect(coordinator.draft.verificationError != nil)
    }

    @Test(arguments: [false, true])
    func confirmedReplacementRechecksWorkAfterDrain(workArrives: Bool) async {
        let context = Context()
        context.transactions.disposition = .confirmReplacement
        context.transactions.loginResults = [.authenticated(accountChanged: true)]
        context.sut.replaceToken(with: "  fixture-new  ")
        let request = Task { await context.sut.submit() }
        await context.validator.waitForRequests(1)
        await context.validator.complete(0)
        #expect(await request.value == nil)
        #expect(context.sut.needsReplacementConfirmation)
        #expect(context.transactions.loginTokens.isEmpty)
        let result = await context.sut.confirmReplacement { commit in
            if workArrives { context.transactions.disposition = .unfinishedWork }
            return commit()
        }
        #expect(result == (workArrives ? nil : .authenticated(accountChanged: true)))
        #expect(context.sut.blockedBySavedWork == workArrives)
        #expect(context.transactions.loginTokens == (workArrives ? [] : ["fixture-new"]))
        #expect(await context.sut.confirmReplacement(using: { $0() }) == nil)
        #expect(await context.validator.tokens.count == 1)
    }

    @Test(arguments: ["cancel", "edit", "account", "dismiss"])
    func verifiedReplacementExpiresBeforeDestructiveAction(_ change: String) async {
        let context = Context()
        context.transactions.disposition = .confirmReplacement
        context.sut.replaceToken(with: "fixture-new")
        let request = Task { await context.sut.submit() }
        await context.validator.waitForRequests(1)
        await context.validator.complete(0)
        #expect(await request.value == nil)
        #expect(context.sut.needsReplacementConfirmation)
        switch change {
        case "edit": context.sut.replaceToken(with: "unverified")
        case "account": context.revision.value += 1
        case "dismiss": context.sut.dismiss()
        default: context.sut.cancelVerification()
        }
        #expect(await context.sut.confirmReplacement(using: { $0() }) == nil)
        #expect(!context.sut.needsReplacementConfirmation)
        #expect(context.transactions.loginTokens.isEmpty)
    }

    @Test(arguments: [AuthenticationLoginDisposition.confirmReplacement, .unfinishedWork, .unavailable])
    func verifiedTokenAloneNeverAuthorizesClearing(_ state: AuthenticationLoginDisposition) async {
        let context = Context()
        context.transactions.disposition = state
        context.sut.replaceToken(with: "fixture-new")
        let request = Task { await context.sut.submit() }
        await context.validator.waitForRequests(1)
        await context.validator.complete(0)
        #expect(await request.value == nil)
        #expect(context.transactions.loginTokens.isEmpty)
        context.sut.cancelVerification()
        #expect(context.sut.draft.token.isEmpty)
        #expect(context.sut.retryTransaction() == nil)
    }

    @Test
    func savedWorkAppearingDuringDrainPreventsLoginAndRetry() async {
        let context = Context()
        context.sut.replaceToken(with: "fixture-new")
        let request = Task {
            await context.sut.submit { commit in
                context.transactions.disposition = .unfinishedWork
                return commit()
            }
        }
        await context.validator.waitForRequests(1)
        await context.validator.complete(0)
        #expect(await request.value == nil)
        #expect(context.transactions.loginTokens.isEmpty)
        #expect(context.sut.retryTransaction() == nil)
        #expect(context.sut.draft.verificationError != nil)
    }

    @Test
    func previousSaveFailureCannotAuthorizeRetryOverNewWork() async {
        let context = Context()
        context.transactions.loginResults = [.failed(.credentialSave)]
        context.sut.replaceToken(with: "fixture-new")
        let request = Task { await context.sut.submit() }
        await context.validator.waitForRequests(1)
        await context.validator.complete(0)
        #expect(await request.value == .failed(.credentialSave))
        context.transactions.disposition = .unfinishedWork
        #expect(context.sut.retryTransaction() == nil)
        #expect(context.transactions.loginTokens.count == 1)
        #expect(context.sut.recoveryPresentation == nil)
    }

    @Test(arguments: ["", " \n\t "])
    func blankDraftDoesNotVerify(token: String) async {
        let context = Context()
        context.sut.replaceToken(with: token)
        #expect(await context.sut.submit() == nil)
        #expect(await context.validator.tokens.isEmpty)
        #expect(context.transactions.loginTokens.isEmpty)
        #expect(context.sut.draft.verificationError == "Enter your API token to continue.")
    }

    @Test
    func normalizedDraftVerifiesOnceBeforeTransaction() async {
        let context = Context()
        context.sut.replaceToken(with: "  fixture-private-token\n")
        let request = Task { await context.sut.submit() }
        await context.validator.waitForRequests(1)
        #expect(await context.sut.submit() == nil)
        #expect(await context.validator.tokens == ["fixture-private-token"])
        #expect(context.transactions.loginTokens.isEmpty)
        await context.validator.complete(0)
        #expect(await request.value == .authenticated(accountChanged: false))
        #expect(context.transactions.loginTokens == ["fixture-private-token"])
        #expect(context.sut.draft.token.isEmpty)
        #expect(context.sut.isSubmitting == false)
    }

    @Test(arguments: VerificationFailure.allCases)
    fileprivate func verifierFailureNeverCommits(failure: VerificationFailure) async {
        let context = Context()
        context.sut.replaceToken(with: "fixture-private-token")
        let request = Task { await context.sut.submit() }
        await context.validator.waitForRequests(1)
        await context.validator.complete(0, error: failure.error)
        #expect(await request.value == nil)
        #expect(context.transactions.loginTokens.isEmpty)
        #expect(context.sut.draft.verificationError != nil)
        #expect(context.sut.draft.verificationError?.contains("fixture-private-token") == false)
    }

    @Test
    func verifierCancellationDoesNotPresentFailure() async {
        let context = Context()
        context.sut.replaceToken(with: "fixture-private-token")
        let request = Task { await context.sut.submit() }
        await context.validator.waitForRequests(1)
        await context.validator.complete(0, error: CancellationError())
        #expect(await request.value == nil)
        #expect(context.sut.draft.verificationError == nil)
        #expect(context.transactions.loginTokens.isEmpty)
        #expect(context.sut.isSubmitting == false)
    }

    @Test
    func ownCleanupFailureRetainsIntentAndRepeatedRetriesRebind() async {
        let context = Context()
        context.transactions.loginResults = [.failed(.credentialSave), .failed(.credentialSave), .authenticated(accountChanged: true)]
        context.installCleanup()
        context.sut.replaceToken(with: "fixture-private-token")
        let request = Task { await context.sut.submit() }
        await context.validator.waitForRequests(1)
        await context.validator.complete(0)
        #expect(await request.value == .failed(.credentialSave))
        #expect(context.revision.value == 1)
        #expect(context.sut.recoveryPresentation?.message == "WaniKani verified the credential, but this iPhone couldn’t save it. Local account cleanup may already have completed.")
        #expect(context.sut.retryTransaction() == .failed(.credentialSave))
        #expect(context.revision.value == 2)
        #expect(context.sut.recoveryPresentation?.operation == .login)
        #expect(context.sut.retryTransaction() == .authenticated(accountChanged: true))
        #expect(context.revision.value == 3)
        #expect(context.transactions.loginTokens == Array(repeating: "fixture-private-token", count: 3))
        #expect(await context.validator.tokens.count == 1)
        #expect(context.sut.recoveryPresentation == nil)
        #expect(context.sut.draft.token.isEmpty)
    }

    @Test(arguments: [AuthenticationTransactionFailure.accountClear, .credentialDelete])
    func sampleKeyCannotDiscardPendingSignOutRecovery(_ failure: AuthenticationTransactionFailure) async {
        let transactions = Transactions()
        transactions.logoutResults = [.failed(failure), .signedOut]
        let validator = CountingValidator()
        let coordinator = AuthenticationSignInCoordinator(
            validator: validator, transactions: transactions, accountRevision: { 0 }
        )
        #expect(coordinator.signOut() == .failed(failure))
        let clears = transactions.clearFailureCount

        coordinator.replaceToken(with: " IMIYOMI-DEMO ")
        #expect(!coordinator.allowsSubmission(at: Date()))
        #expect(await coordinator.submit() == nil)
        #expect(coordinator.recoveryPresentation?.operation == .logout)
        #expect(transactions.clearFailureCount == clears)
        #expect(transactions.logoutCount == 1)
        #expect(transactions.loginTokens.isEmpty)
        #expect(await validator.count == 0)

        #expect(coordinator.retryTransaction() == .signedOut)
        #expect(transactions.logoutCount == 2)
        #expect(coordinator.recoveryPresentation == nil)
    }

    @Test
    func signOutDeleteFailureCanRetryAfterOwnCleanup() {
        let context = Context()
        context.transactions.logoutResults = [.failed(.credentialDelete), .signedOut]
        context.installCleanup()
        #expect(context.sut.signOut() == .failed(.credentialDelete))
        #expect(context.revision.value == 1)
        #expect(context.sut.recoveryPresentation?.operation == .logout)
        #expect(context.sut.retryTransaction() == .signedOut)
        #expect(context.revision.value == 2)
        #expect(context.transactions.logoutCount == 2)
        #expect(context.transactions.loginTokens.isEmpty)
        #expect(context.sut.recoveryPresentation == nil)
    }

    @Test(arguments: [false, true])
    func unrelatedRevisionDiscardsRecoveryWithoutClearingNewFailure(isLogout: Bool) async {
        let context = Context()
        context.transactions.loginResults = [.failed(.credentialSave)]
        context.transactions.logoutResults = [.failed(.credentialDelete)]
        if isLogout {
            #expect(context.sut.signOut() == .failed(.credentialDelete))
        } else {
            context.sut.replaceToken(with: "fixture-private-token")
            let request = Task { await context.sut.submit() }
            await context.validator.waitForRequests(1)
            await context.validator.complete(0)
            #expect(await request.value == .failed(.credentialSave))
        }
        let callsBefore = context.transactions.loginTokens.count + context.transactions.logoutCount
        context.revision.value += 1
        #expect(context.sut.retryTransaction() == nil)
        context.sut.dismiss()
        #expect(context.transactions.loginTokens.count + context.transactions.logoutCount == callsBefore)
        #expect(context.transactions.clearFailureCount == 0)
        #expect(context.sut.recoveryPresentation == nil)
    }

    @Test(arguments: Invalidation.allCases, [false, true])
    fileprivate func invalidatedVerifierCannotCommitOrShowError(invalidation: Invalidation, fails: Bool) async {
        let context = Context()
        context.sut.replaceToken(with: "fixture-private-token")
        let request = Task { await context.sut.submit() }
        await context.validator.waitForRequests(1)
        switch invalidation {
        case .taskCancellation: request.cancel()
        case .verificationCancellation: context.sut.cancelVerification()
        case .dismissal: context.sut.dismiss()
        case .revisionOnly: context.revision.value += 1
        case .accountChange:
            context.revision.value += 1
            context.sut.accountDidChange()
        case .signOut: _ = context.sut.signOut()
        case .draftChange: context.sut.replaceToken(with: "fixture-new-draft")
        }
        await context.validator.complete(0, error: fails ? VerificationFailure.privateError.error : nil)
        #expect(await request.value == nil)
        #expect(context.transactions.loginTokens.isEmpty)
        #expect(context.sut.draft.verificationError == nil)
        #expect(context.sut.isSubmitting == false)
    }

    @Test(arguments: [false, true])
    func oldCompletionCannotResetNewSubmission(fails: Bool) async {
        let context = Context()
        context.sut.replaceToken(with: "fixture-first")
        let first = Task { await context.sut.submit() }
        await context.validator.waitForRequests(1)
        context.sut.replaceToken(with: "fixture-second")
        let second = Task { await context.sut.submit() }
        await context.validator.waitForRequests(2)
        await context.validator.complete(0, error: fails ? VerificationFailure.privateError.error : nil)
        #expect(await first.value == nil)
        #expect(context.sut.isSubmitting == true)
        #expect(context.sut.draft.verificationError == nil)
        #expect(context.transactions.loginTokens.isEmpty)
        await context.validator.complete(1)
        #expect(await second.value == .authenticated(accountChanged: false))
        #expect(context.transactions.loginTokens == ["fixture-second"])
    }

    @Test
    func serverDeadlineSurvivesCancelEditAndAccountScreenDismissal() async {
        let context = Context()
        context.sut.replaceToken(with: "fixture-first")
        let first = Task { await context.sut.submit() }
        await context.validator.waitForRequests(1)
        await context.validator.complete(0, error: NetworkError.rateLimited(retryAfter: 30))
        #expect(await first.value == nil)
        context.sut.cancelVerification()
        context.sut.replaceToken(with: "fixture-edit")
        context.sut.dismiss()
        #expect(context.sut.draft.token.isEmpty)
        // The root retains this same coordinator when it creates the next Account view.
        context.sut.replaceToken(with: "fixture-reopened")
        context.revision.date.addTimeInterval(29)
        #expect(context.sut.actionTitle(at: context.revision.date) == "Try Again in 1 Second")
        #expect(await context.sut.submit() == nil)
        #expect(await context.validator.tokens.count == 1)
        context.revision.date.addTimeInterval(1)
        #expect(context.sut.allowsSubmission(at: context.revision.date))
        let second = Task { await context.sut.submit() }
        await context.validator.waitForRequests(2)
        await context.validator.complete(1)
        #expect(await second.value == .authenticated(accountChanged: false))
        #expect(context.transactions.loginTokens == ["fixture-reopened"])
    }

    @Test
    func dismissalClearsPrivateLocalRetry() async {
        let context = Context()
        context.transactions.loginResults = [.failed(.credentialSave)]
        context.sut.replaceToken(with: "fixture-private-token")
        let request = Task { await context.sut.submit() }
        await context.validator.waitForRequests(1)
        await context.validator.complete(0)
        #expect(await request.value == .failed(.credentialSave))
        context.sut.dismiss()
        #expect(context.sut.draft.token.isEmpty)
        #expect(context.sut.recoveryPresentation == nil)
        #expect(context.sut.retryTransaction() == nil)
        #expect(context.transactions.loginTokens.count == 1)
    }
}

private enum VerificationFailure: CaseIterable, Sendable {
    case unauthorized, offline, server, rateLimited, blocked, privateError
    var error: Error {
        switch self {
        case .unauthorized: NetworkError.unauthorized
        case .offline: NetworkError.noConnection
        case .server: NetworkError.serverError(statusCode: 503)
        case .rateLimited: NetworkError.rateLimited(retryAfter: 30)
        case .blocked: NetworkError.requestBlockedByPolicy
        case .privateError: PrivateError()
        }
    }
}

private struct PrivateError: LocalizedError {
    var errorDescription: String? { "fixture-private-token" }
}

private enum Invalidation: CaseIterable, Sendable {
    case taskCancellation, verificationCancellation, dismissal, revisionOnly, accountChange, signOut, draftChange
}

private actor CountingValidator: APITokenValidating {
    private(set) var count = 0
    func validate(apiToken: String) async throws { count += 1 }
}

private actor GatedValidator: APITokenValidating {
    private(set) var tokens: [String] = []
    private var requests: [Int: CheckedContinuation<Void, Error>] = [:]
    private var waiters: [(Int, CheckedContinuation<Void, Never>)] = []

    func validate(apiToken: String) async throws {
        let index = tokens.count
        tokens.append(apiToken)
        try await withCheckedThrowingContinuation { continuation in
            requests[index] = continuation
            let ready = waiters.filter { tokens.count >= $0.0 }
            waiters.removeAll { tokens.count >= $0.0 }
            ready.forEach { $0.1.resume() }
        }
    }

    func waitForRequests(_ count: Int) async {
        guard tokens.count < count else { return }
        await withCheckedContinuation { waiters.append((count, $0)) }
    }

    func complete(_ index: Int, error: Error? = nil) {
        guard let request = requests.removeValue(forKey: index) else {
            Issue.record("Missing controlled verification request")
            return
        }
        if let error { request.resume(throwing: error) } else { request.resume() }
    }
}

@MainActor
private final class Revision {
    var value = 0
    var date = Date(timeIntervalSince1970: 1_800_000_000)
}

@MainActor
private final class Transactions: AuthenticationTransactionPerforming {
    var disposition = AuthenticationLoginDisposition.connect
    func loginDisposition(for apiKey: String) -> AuthenticationLoginDisposition { disposition }

    var loginResults: [AuthenticationTransactionResult] = []
    var logoutResults: [AuthenticationTransactionResult] = []
    var loginTokens: [String] = []
    var logoutCount = 0
    var clearFailureCount = 0
    var clear: (() -> Void)?
    func login(apiKey: String) -> AuthenticationTransactionResult {
        loginTokens.append(apiKey)
        clear?()
        return loginResults.isEmpty ? .authenticated(accountChanged: false) : loginResults.removeFirst()
    }
    func logout() -> AuthenticationTransactionResult {
        logoutCount += 1
        clear?()
        return logoutResults.isEmpty ? .signedOut : logoutResults.removeFirst()
    }
    func clearTransactionFailure() { clearFailureCount += 1 }
}

@MainActor
private struct Context {
    let validator: GatedValidator
    let transactions: Transactions
    let revision: Revision
    let sut: AuthenticationSignInCoordinator
    init() {
        let validator = GatedValidator(), transactions = Transactions(), revision = Revision()
        self.validator = validator
        self.transactions = transactions
        self.revision = revision
        sut = AuthenticationSignInCoordinator(
            validator: validator, transactions: transactions,
            accountRevision: { revision.value }, now: { revision.date }
        )
    }
    func installCleanup() {
        transactions.clear = { [weak sut, revision] in
            revision.value += 1
            sut?.accountDidChange()
        }
    }
}
