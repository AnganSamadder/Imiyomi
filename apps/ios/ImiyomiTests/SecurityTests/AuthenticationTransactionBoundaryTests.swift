import Foundation
import Testing
@testable import WaniKaniCore

@MainActor
struct AuthenticationTransactionBoundaryTests {
    @Test(arguments: BoundaryOperation.allCases, BoundaryInvalidation.allCases)
    fileprivate func invalidationDuringDrainPreventsLocalCommit(
        operation: BoundaryOperation, invalidation: BoundaryInvalidation
    ) async {
        let context = BoundaryContext()
        context.prepare(operation)
        let callsBefore = context.transactions.calls
        let request = Task { await context.perform(operation) }
        await context.boundary.waitUntilEntered()
        #expect(context.transactions.calls == callsBefore)

        switch invalidation {
        case .cancellation: request.cancel()
        case .revisionChange: context.revision.value += 1
        case .dismissal: context.sut.dismiss()
        }
        context.boundary.resume()

        #expect(await request.value == nil)
        #expect(context.transactions.calls == callsBefore)
        #expect(context.sut.isSubmitting == false)
    }

    @Test(arguments: BoundaryOperation.allCases)
    fileprivate func boundaryCommitsOnceAndExpiresAfterReturn(operation: BoundaryOperation) async {
        let context = BoundaryContext()
        context.prepare(operation)
        let callsBefore = context.transactions.calls
        context.boundary.invokeTwice = true
        let request = Task { await context.perform(operation) }
        await context.boundary.waitUntilEntered()
        #expect(context.transactions.calls == callsBefore)
        context.boundary.resume()

        #expect(await request.value == operation.success)
        #expect(context.transactions.calls == callsBefore + 1)
        #expect(context.boundary.secondResult == nil)
        #expect(context.boundary.retainedTransaction?() == nil)
        #expect(context.transactions.calls == callsBefore + 1)
    }

    @Test
    func oldBoundaryCannotCommitAfterNewDraftSucceeds() async {
        let context = BoundaryContext()
        context.prepare(.submit)
        let request = Task { await context.perform(.submit) }
        await context.boundary.waitUntilEntered()
        context.sut.replaceToken(with: "fixture-newer-token")
        #expect(await context.sut.submit() == .authenticated(accountChanged: false))
        context.boundary.resume()

        #expect(await request.value == nil)
        #expect(context.transactions.calls == 1)
        #expect(context.sut.draft.token.isEmpty)
        #expect(context.sut.recoveryPresentation == nil)
    }

    @Test
    func unusedBoundaryCannotFabricateOrCommitResultAfterReturn() async {
        let context = BoundaryContext()
        context.prepare(.submit)
        var retainedTransaction: (@MainActor () -> AuthenticationTransactionResult?)?
        let result = await context.sut.submit { transaction in
            retainedTransaction = transaction
            return .authenticated(accountChanged: true)
        }

        #expect(result == nil)
        #expect(context.transactions.calls == 0)
        #expect(retainedTransaction?() == nil)
        #expect(context.transactions.calls == 0)
    }

    @Test
    func canceledRecoveryCannotBeRetriedAfterDrain() async {
        let context = BoundaryContext()
        context.prepare(.retry)
        let request = Task { await context.perform(.retry) }
        await context.boundary.waitUntilEntered()
        context.sut.cancelRecovery()
        context.boundary.resume()

        #expect(await request.value == nil)
        #expect(context.transactions.calls == 1)
        #expect(context.sut.recoveryPresentation == nil)
    }

    @Test
    func newerSameRevisionRecoverySupersedesDelayedRetry() async {
        let context = BoundaryContext()
        context.prepare(.retry)
        let request = Task { await context.perform(.retry) }
        await context.boundary.waitUntilEntered()
        context.transactions.nextResult = .failed(.accountClear)
        #expect(context.sut.retryTransaction() == .failed(.accountClear))
        context.boundary.resume()

        #expect(await request.value == nil)
        #expect(context.transactions.calls == 2)
        #expect(context.sut.recoveryPresentation?.operation == .logout)
        #expect(
            context.sut.recoveryPresentation?.message
                == "Imiyomi couldn’t clear your account data on this iPhone. You’re still signed in."
        )
    }

    @Test(arguments: BoundaryOperation.allCases)
    fileprivate func ownSynchronousCleanupStillRecordsItsResult(operation: BoundaryOperation) async {
        let context = BoundaryContext()
        context.prepare(operation)
        context.transactions.nextResult = .failed(.credentialDelete)
        context.transactions.onCommit = { [sut = context.sut, revision = context.revision] in
            revision.value += 1
            sut.accountDidChange()
        }
        let request = Task { await context.perform(operation) }
        await context.boundary.waitUntilEntered()
        context.boundary.resume()

        #expect(await request.value == .failed(.credentialDelete))
        #expect(context.revision.value == 1)
        #expect(context.sut.recoveryPresentation != nil)
        #expect(context.sut.retryTransaction() == operation.success)
    }
}

private enum BoundaryOperation: CaseIterable, Sendable {
    case submit, signOut, retry
    var success: AuthenticationTransactionResult {
        self == .submit ? .authenticated(accountChanged: false) : .signedOut
    }
}

private enum BoundaryInvalidation: CaseIterable, Sendable {
    case cancellation, revisionChange, dismissal
}

private struct BoundaryValidator: APITokenValidating {
    func validate(apiToken: String) async throws {}
}

@MainActor
private final class BoundaryRevision {
    var value = 0
}

@MainActor
private final class BoundaryTransactions: AuthenticationTransactionPerforming {
    func loginDisposition(for apiKey: String) -> AuthenticationLoginDisposition { .connect }

    var calls = 0
    var nextResult: AuthenticationTransactionResult?
    var onCommit: (() -> Void)?
    func login(apiKey: String) -> AuthenticationTransactionResult {
        commit(default: .authenticated(accountChanged: false))
    }
    func logout() -> AuthenticationTransactionResult { commit(default: .signedOut) }
    func clearTransactionFailure() {}
    private func commit(default result: AuthenticationTransactionResult) -> AuthenticationTransactionResult {
        calls += 1
        onCommit?()
        defer { nextResult = nil }
        return nextResult ?? result
    }
}

@MainActor
private final class DelayedTransactionBoundary {
    var invokeTwice = false
    var secondResult: AuthenticationTransactionResult?
    var retainedTransaction: (@MainActor () -> AuthenticationTransactionResult?)?
    private var entered = false
    private var waiter: CheckedContinuation<Void, Never>?
    private var continuation: CheckedContinuation<Void, Never>?

    func run(_ transaction: @escaping @MainActor () -> AuthenticationTransactionResult?) async -> AuthenticationTransactionResult? {
        retainedTransaction = transaction
        await withCheckedContinuation {
            continuation = $0
            entered = true
            waiter?.resume()
            waiter = nil
        }
        let result = transaction()
        if invokeTwice { secondResult = transaction() }
        return result
    }

    func waitUntilEntered() async {
        if entered { return }
        await withCheckedContinuation { waiter = $0 }
    }

    func resume() {
        guard let continuation else {
            Issue.record("The boundary must enter before it is released")
            return
        }
        self.continuation = nil
        continuation.resume()
    }
}

@MainActor
private struct BoundaryContext {
    let transactions = BoundaryTransactions()
    let revision = BoundaryRevision()
    let boundary = DelayedTransactionBoundary()
    let sut: AuthenticationSignInCoordinator

    init() {
        sut = AuthenticationSignInCoordinator(
            validator: BoundaryValidator(), transactions: transactions,
            accountRevision: { [revision] in revision.value }
        )
    }

    func prepare(_ operation: BoundaryOperation) {
        if operation == .retry {
            transactions.nextResult = .failed(.credentialDelete)
            #expect(sut.signOut() == .failed(.credentialDelete))
        } else if operation == .submit {
            sut.replaceToken(with: "fixture-boundary-token")
        }
    }

    func perform(_ operation: BoundaryOperation) async -> AuthenticationTransactionResult? {
        switch operation {
        case .submit: await sut.submit(using: boundary.run)
        case .signOut: await sut.signOut(using: boundary.run)
        case .retry: await sut.retryTransaction(using: boundary.run)
        }
    }
}
