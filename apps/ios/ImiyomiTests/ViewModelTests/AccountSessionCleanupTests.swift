import Testing
import WaniKaniCore
@testable import WaniKani

@MainActor
struct AccountSessionCleanupTests {
    @Test
    func cancellingFailedCleanupKeepsOldTokenAndOffersFreshReplacementBeforeSync() async throws {
        let session = AccountSessionState()
        let manager = AuthenticationManager.fixture(sessionManager: session)
        #expect(manager.login(apiKey: "fixture-original") == .authenticated(accountChanged: false))
        let coordinator = AuthenticationSignInCoordinator(
            validator: LocalCredentialCheck(), transactions: manager, accountRevision: { session.revision }
        )
        session.coordinator = coordinator
        session.additionalCleanup = { throw AccountSessionCleanupFailure.additional }
        coordinator.replaceToken(with: "fixture-cancelled")
        #expect(await coordinator.submit() == nil)
        #expect(await coordinator.confirmReplacement(using: { $0() }) == .failed(.accountClear))
        coordinator.dismiss()
        #expect(coordinator.retryTransaction() == nil)
        #expect(coordinator.draft.token.isEmpty)
        #expect(manager.apiToken == "fixture-original")
        do {
            try session.requireCompletedCleanup()
            Issue.record("Cancelling the retry must not admit a partially cleared account")
        } catch {
            #expect(RootSyncStatus.failure(for: error).offersTokenEntry)
        }
        session.additionalCleanup = nil
        coordinator.replaceToken(with: "fixture-new")
        #expect(await coordinator.submit() == nil)
        try #require(coordinator.needsReplacementConfirmation)
        #expect(await coordinator.confirmReplacement(using: { $0() }) == .authenticated(accountChanged: true))
        try session.requireCompletedCleanup()
        #expect(manager.apiToken == "fixture-new")
    }

    private struct LocalCredentialCheck: APITokenValidating {
        func validate(apiToken: String) async throws {}
    }

    @Test
    func additionalCleanupObservesRevokedGenerationBeforePersistentCleanup() throws {
        let persistent = AccountSessionCleanupSpy()
        let session = AccountSessionState(persistentCleanup: persistent)
        let capturedRevision = session.revision
        let isCapturedGenerationCurrent = { session.revision == capturedRevision }
        var events: [String] = []
        defer {
            session.additionalCleanup = nil
            persistent.onClear = nil
        }
        try #require(isCapturedGenerationCurrent())
        try #require(session.cleanupIncomplete == false)

        session.additionalCleanup = {
            events.append("additional")
            #expect(isCapturedGenerationCurrent() == false)
            #expect(session.revision == capturedRevision + 1)
            #expect(session.cleanupIncomplete)
            #expect(persistent.calls == 0)
        }
        persistent.onClear = {
            events.append("persistent")
            #expect(isCapturedGenerationCurrent() == false)
            #expect(session.cleanupIncomplete)
        }

        try session.clearSession()
        events.append("returned")

        #expect(events == ["additional", "persistent", "returned"])
        #expect(persistent.calls == 1)
        #expect(session.revision == capturedRevision + 1)
        #expect(session.cleanupIncomplete == false)
        #expect(isCapturedGenerationCurrent() == false)
    }

    @Test
    func additionalCleanupFailureBlocksPersistenceUntilSuccessfulRetry() throws {
        let persistent = AccountSessionCleanupSpy()
        let session = AccountSessionState(persistentCleanup: persistent)
        let capturedRevision = session.revision
        var events: [String] = []
        defer {
            session.additionalCleanup = nil
            persistent.onClear = nil
        }
        session.additionalCleanup = {
            events.append("additional failed")
            #expect(session.revision == capturedRevision + 1)
            #expect(session.cleanupIncomplete)
            throw AccountSessionCleanupFailure.additional
        }

        #expect(throws: AccountSessionCleanupFailure.additional) {
            try session.clearSession()
        }

        try #require(session.cleanupIncomplete)
        try #require(session.revision == capturedRevision + 1)
        #expect(persistent.calls == 0)
        #expect(events == ["additional failed"])
        let failedRevision = session.revision

        session.additionalCleanup = {
            events.append("additional retry")
            #expect(session.revision == failedRevision + 1)
            #expect(session.cleanupIncomplete)
            #expect(persistent.calls == 0)
        }
        persistent.onClear = {
            events.append("persistent retry")
            #expect(session.revision == failedRevision + 1)
            #expect(session.cleanupIncomplete)
        }

        try session.clearSession()
        events.append("retry returned")

        #expect(events == ["additional failed", "additional retry", "persistent retry", "retry returned"])
        #expect(persistent.calls == 1)
        #expect(session.revision == failedRevision + 1)
        #expect(session.cleanupIncomplete == false)
        #expect(session.revision != capturedRevision)
    }

    @Test
    func persistentCleanupFailureKeepsLatchSetUntilSuccessfulRetry() throws {
        let persistent = AccountSessionCleanupSpy()
        let session = AccountSessionState(persistentCleanup: persistent)
        let capturedRevision = session.revision
        var events: [String] = []
        defer {
            session.additionalCleanup = nil
            persistent.onClear = nil
        }
        session.additionalCleanup = {
            events.append("additional")
            #expect(session.revision != capturedRevision)
            #expect(session.cleanupIncomplete)
        }
        persistent.onClear = {
            events.append("persistent failed")
            #expect(session.revision == capturedRevision + 1)
            #expect(session.cleanupIncomplete)
            throw AccountSessionCleanupFailure.persistent
        }

        #expect(throws: AccountSessionCleanupFailure.persistent) {
            try session.clearSession()
        }

        try #require(session.cleanupIncomplete)
        try #require(session.revision == capturedRevision + 1)
        #expect(persistent.calls == 1)
        #expect(events == ["additional", "persistent failed"])
        let failedRevision = session.revision
        persistent.onClear = {
            events.append("persistent retry")
            #expect(session.revision == failedRevision + 1)
            #expect(session.cleanupIncomplete)
        }

        try session.clearSession()
        events.append("retry returned")

        #expect(events == ["additional", "persistent failed", "additional", "persistent retry", "retry returned"])
        #expect(persistent.calls == 2)
        #expect(session.revision == failedRevision + 1)
        #expect(session.cleanupIncomplete == false)
    }
}

private enum AccountSessionCleanupFailure: Error, Equatable {
    case additional
    case persistent
}

@MainActor
private final class AccountSessionCleanupSpy: SessionClearing {
    func blocksLogin(replacingCredential: Bool) -> Bool { false }

    private(set) var calls = 0
    var onClear: (@MainActor () throws -> Void)?

    func clearSession() throws {
        calls += 1
        try onClear?()
    }
}
