import Foundation
import Testing
import WaniKaniCore

struct CommunitySessionCoordinatorTests {
    private let nonce = "synthetic-nonce-01234567890123456789"
    private let callback = URL(string: "wanikani-fixture://community/authorization")!

    @Test func setupUsesOfficialHostAndConsumesCorrelatedCallbackOnce() async throws {
        let store = CommunityFixtureAuthSessionRecorder()
        let verifier = SessionVerifier()
        let coordinator = makeCoordinator(store: store, verifier: verifier)
        let url = try await begin(coordinator)
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(components.scheme == "https")
        #expect(components.host == "community.wanikani.com")
        #expect(components.path == "/user-api-key/new")
        #expect(components.queryItems?.first(where: { $0.name == "scopes" })?.value == "read,write")
        #expect(components.queryItems?.first(where: { $0.name == "padding" })?.value == "oaep")
        #expect(await store.recordedOperations() == [.load])

        await coordinator.completeAuthorization(callbackURL: responseURL())
        #expect(await coordinator.state == .authorized(.init(userID: 7, scopes: ["read", "write"])))
        #expect(await store.recordedOperations() == [.load, .save])
        await coordinator.completeAuthorization(callbackURL: responseURL())
        #expect(await verifier.calls == 1)
        #expect(await store.recordedOperations() == [.load, .save])
    }

    @Test func wrongNonceAndWrongCallbackNeverReachVerifierOrStore() async throws {
        for wrongNonce in [true, false] {
            let store = CommunityFixtureAuthSessionRecorder()
            let verifier = SessionVerifier()
            let coordinator = makeCoordinator(store: store, verifier: verifier)
            _ = try await begin(coordinator, payloadNonce: wrongNonce ? "wrong" : nonce)
            let response = wrongNonce ? responseURL() : responseURL(host: "another-account")
            await coordinator.completeAuthorization(callbackURL: response)
            #expect(await coordinator.state == .failed(wrongNonce ? .invalidPayload : .invalidCallback))
            #expect(await verifier.calls == 0)
            #expect(await store.recordedOperations() == [.load])
        }
    }

    @Test func cancelledAttemptRejectsLateCallback() async throws {
        let store = CommunityFixtureAuthSessionRecorder()
        let verifier = SessionVerifier()
        let coordinator = makeCoordinator(store: store, verifier: verifier)
        _ = try await begin(coordinator)
        await coordinator.cancelAuthorization()
        await coordinator.completeAuthorization(callbackURL: responseURL())
        #expect(await coordinator.state == .signedOut)
        #expect(await verifier.calls == 0)
        #expect(await store.recordedOperations() == [.load])
    }

    @Test func cancellationDuringVerificationCannotSaveOrActivate() async throws {
        let store = CommunityFixtureAuthSessionRecorder()
        let verifier = HeldSessionVerifier()
        let coordinator = CommunitySessionCoordinator(store: store, verifier: verifier, revoker: SessionRevoker())
        _ = try await begin(coordinator)
        let completion = Task { await coordinator.completeAuthorization(callbackURL: responseURL()) }
        await verifier.waitUntilEntered()
        await coordinator.cancelAuthorization()
        #expect(await coordinator.state == .cancelling)
        await verifier.release()
        await completion.value
        #expect(await coordinator.state == .signedOut)
        #expect(await store.recordedOperations() == [.load])
    }

    @Test func restoreRequiresVerifiedWriteScopeAndDoesNotTrustStoredToken() async {
        let store = CommunityFixtureAuthSessionRecorder(token: "synthetic-credential")
        let verifier = SessionVerifier(scopes: ["read"])
        let coordinator = makeCoordinator(store: store, verifier: verifier)
        await coordinator.restore()
        #expect(await coordinator.state == .failed(.permissionDenied))
        #expect(await verifier.calls == 1)
        #expect(await store.recordedOperations() == [.load])
    }

    @Test func verifiedRestoreAndLocalSignOutDoNotRevokeServerKey() async {
        let store = CommunityFixtureAuthSessionRecorder(token: "synthetic-credential")
        let revoker = SessionRevoker()
        let coordinator = CommunitySessionCoordinator(store: store, verifier: SessionVerifier(), revoker: revoker)
        await coordinator.restore()
        #expect(await coordinator.state == .authorized(.init(userID: 7, scopes: ["read", "write"])))
        await coordinator.signOutOnDevice()
        #expect(await coordinator.state == .signedOut)
        #expect(await store.recordedOperations() == [.load, .delete])
        #expect(await revoker.calls == 0)
    }

    @Test func uncertainRevocationBlocksRestoreAndNeverRedispatches() async {
        let store = CommunityFixtureAuthSessionRecorder(token: "synthetic-credential")
        let revoker = SessionRevoker(fails: true)
        let coordinator = CommunitySessionCoordinator(store: store, verifier: SessionVerifier(), revoker: revoker)
        await coordinator.restore()
        await coordinator.revokeConfirmedSession()
        #expect(await coordinator.state == .failed(.revocationUnconfirmed))
        await coordinator.restore()
        await coordinator.revokeConfirmedSession()
        #expect(await coordinator.state == .failed(.revocationUnconfirmed))
        #expect(await revoker.calls == 1)
        #expect(await store.recordedOperations() == [.load, .load])
        await coordinator.signOutOnDevice()
        #expect(await coordinator.state == .signedOut)
    }

    @Test func confirmedRevocationStillRequiresSuccessfulLocalRemoval() async {
        let store = CommunityFixtureAuthSessionRecorder(token: "synthetic-credential", failsOnce: [.delete])
        let revoker = SessionRevoker()
        let coordinator = CommunitySessionCoordinator(store: store, verifier: SessionVerifier(), revoker: revoker)
        await coordinator.restore()
        await coordinator.revokeConfirmedSession()
        #expect(await coordinator.state == .failed(.cleanupFailed))
        await coordinator.restore()
        #expect(await coordinator.state == .failed(.cleanupFailed))
        await coordinator.signOutOnDevice()
        #expect(await coordinator.state == .signedOut)
        #expect(await revoker.calls == 1)
    }

    @Test func confirmedRevocationClearsLocalCredentialOnlyAfterServerSuccess() async {
        let store = CommunityFixtureAuthSessionRecorder(token: "synthetic-credential")
        let revoker = SessionRevoker()
        let coordinator = CommunitySessionCoordinator(store: store, verifier: SessionVerifier(), revoker: revoker)
        await coordinator.restore()
        await coordinator.revokeConfirmedSession()
        #expect(await coordinator.state == .revoked)
        #expect(await store.recordedOperations() == [.load, .load, .delete])
        #expect(await revoker.calls == 1)
    }

    @Test func failedSecureSaveCannotBeBypassedByRestore() async throws {
        let store = CommunityFixtureAuthSessionRecorder(failsOnce: [.save])
        let verifier = SessionVerifier()
        let coordinator = makeCoordinator(store: store, verifier: verifier)
        _ = try await begin(coordinator)
        await coordinator.completeAuthorization(callbackURL: responseURL())
        #expect(await coordinator.state == .failed(.persistenceFailed))
        await coordinator.restore()
        #expect(await coordinator.state == .failed(.persistenceFailed))
        #expect(await store.recordedOperations() == [.load, .save])
        await coordinator.signOutOnDevice()
        #expect(await coordinator.state == .signedOut)
    }

    @Test(.timeLimit(.minutes(1)), arguments: [true, false])
    func signOutDrainsHeldVerificationBeforeReturning(restoring: Bool) async throws {
        let store = CommunityFixtureAuthSessionRecorder(token: restoring ? "synthetic-credential" : nil)
        let verifier = HeldSessionVerifier()
        let revoker = SessionRevoker()
        let coordinator = CommunitySessionCoordinator(store: store, verifier: verifier, revoker: revoker)
        if !restoring { _ = try await begin(coordinator) }
        let work = Task {
            if restoring { await coordinator.restore() }
            else { await coordinator.completeAuthorization(callbackURL: responseURL()) }
        }
        await verifier.waitUntilEntered()
        let completion = SignOutCompletionSignal()
        let signOut = Task {
            let result = await coordinator.signOutOnDevice()
            await completion.markReturned()
            return result
        }
        // Stop on an erroneous early return too, so the regression reports the
        // bad outcome instead of leaving the held verifier suspended forever.
        while await coordinator.state == .verifying {
            if await completion.returned { break }
            await Task.yield()
        }
        #expect(await coordinator.state == .clearing)
        #expect(await completion.returned == false)
        await verifier.release()
        await work.value
        #expect(await signOut.value == .signedOut)
        #expect(await coordinator.state == .signedOut)
        #expect(await store.recordedOperations() == [.load, .delete])
        #expect(try await store.currentAuthToken() == nil)
        #expect(await revoker.calls == 0)
        await coordinator.completeAuthorization(callbackURL: responseURL())
        #expect(await coordinator.state == .signedOut)
    }

    @Test(.timeLimit(.minutes(1)))
    func signOutDrainsHeldSaveAndClearsOnceWithoutReactivation() async throws {
        let store = HeldSessionSaveStore()
        let revoker = SessionRevoker()
        let coordinator = CommunitySessionCoordinator(store: store, verifier: SessionVerifier(), revoker: revoker)
        _ = try await begin(coordinator)
        let work = Task { await coordinator.completeAuthorization(callbackURL: responseURL()) }
        await store.waitUntilSaveEntered()
        let completion = SignOutCompletionSignal()
        let signOut = Task {
            let result = await coordinator.signOutOnDevice()
            await completion.markReturned()
            return result
        }
        while await coordinator.state == .saving {
            if await completion.returned { break }
            await Task.yield()
        }
        #expect(await coordinator.state == .clearing)
        #expect(await completion.returned == false)
        #expect(await store.deleteCount == 0)
        await store.releaseSave()
        await work.value
        #expect(await signOut.value == .signedOut)
        #expect(await coordinator.state == .signedOut)
        #expect(await store.deleteCount == 1)
        #expect(await store.currentAuthToken() == nil)
        #expect(await revoker.calls == 0)
        await coordinator.completeAuthorization(callbackURL: responseURL())
        #expect(await coordinator.state == .signedOut)
        #expect(await store.deleteCount == 1)
    }

    private func makeCoordinator(store: CommunityFixtureAuthSessionRecorder, verifier: SessionVerifier) -> CommunitySessionCoordinator {
        CommunitySessionCoordinator(store: store, verifier: verifier, revoker: SessionRevoker())
    }

    private func begin(_ coordinator: CommunitySessionCoordinator, payloadNonce: String? = nil) async throws -> URL {
        await coordinator.restore()
        let data = try JSONSerialization.data(withJSONObject: [
            "key": "synthetic-credential", "nonce": payloadNonce ?? nonce, "api": 4
        ])
        return try await coordinator.beginAuthorization(
            callbackURL: callback, clientID: "synthetic-client", publicKeyPEM: "synthetic-public-key",
            nonce: nonce, decryptor: FixturePayloadDecryptor(data: data)
        )
    }

    private func responseURL(host: String = "community") -> URL {
        var parts = URLComponents()
        parts.scheme = "wanikani-fixture"
        parts.host = host
        parts.path = "/authorization"
        parts.queryItems = [URLQueryItem(name: "payload", value: Data("encrypted-fixture".utf8).base64EncodedString())]
        return parts.url!
    }
}

private struct FixturePayloadDecryptor: CommunityAuthorizationPayloadDecrypting {
    let data: Data
    func decrypt(_ encryptedPayload: Data) throws -> Data { data }
}

private actor SessionVerifier: CommunitySessionVerification {
    private(set) var calls = 0
    let scopes: Set<String>
    init(scopes: Set<String> = ["read", "write"]) { self.scopes = scopes }
    func verify(credential: String) async throws -> CommunityVerifiedSession {
        calls += 1
        return .init(userID: 7, scopes: scopes)
    }
}

private actor SessionRevoker: CommunitySessionRevoking {
    private(set) var calls = 0
    let fails: Bool
    init(fails: Bool = false) { self.fails = fails }
    func revoke(credential: String) async throws {
        calls += 1
        if fails { throw CommunitySessionFailure.revocationUnconfirmed }
    }
}

private actor HeldSessionVerifier: CommunitySessionVerification {
    private var entered = false
    private var entryWaiter: CheckedContinuation<Void, Never>?
    private var releaseWaiter: CheckedContinuation<Void, Never>?
    func verify(credential: String) async throws -> CommunityVerifiedSession {
        entered = true
        entryWaiter?.resume()
        entryWaiter = nil
        await withCheckedContinuation { releaseWaiter = $0 }
        return .init(userID: 7, scopes: ["read", "write"])
    }
    func waitUntilEntered() async {
        if entered { return }
        await withCheckedContinuation { entryWaiter = $0 }
    }
    func release() {
        releaseWaiter?.resume()
        releaseWaiter = nil
    }
}

private actor SignOutCompletionSignal {
    private(set) var returned = false
    func markReturned() { returned = true }
}

private actor HeldSessionSaveStore: CommunityAuthSessionStore {
    private var token: String?
    private var saveEntered = false
    private var entryWaiter: CheckedContinuation<Void, Never>?
    private var saveWaiter: CheckedContinuation<Void, Never>?
    private(set) var deleteCount = 0

    func currentAuthToken() async -> String? { token }

    func saveAuthToken(_ token: String) async -> CommunityAuthSessionPersistenceOutcome {
        saveEntered = true
        entryWaiter?.resume()
        entryWaiter = nil
        await withCheckedContinuation { saveWaiter = $0 }
        self.token = token
        return .saved
    }

    func deleteAuthToken() async -> CommunityAuthSessionPersistenceOutcome {
        deleteCount += 1
        token = nil
        return .deleted
    }

    func clearAccountData() async -> CommunityAuthSessionPersistenceOutcome {
        token = nil
        return .accountCleared
    }

    func waitUntilSaveEntered() async {
        if saveEntered { return }
        await withCheckedContinuation { entryWaiter = $0 }
    }

    func releaseSave() {
        saveWaiter?.resume()
        saveWaiter = nil
    }
}
