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
        #expect(components.queryItems?.first(where: { $0.name == "application_name" })?.value == "Imiyomi")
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

    @Test(arguments: [true, false])
    func callbackAllowsLineWrappedBase64ButRejectsOtherCharacters(validWrappedPayload: Bool) async throws {
        let store = CommunityFixtureAuthSessionRecorder()
        let verifier = SessionVerifier()
        let coordinator = makeCoordinator(store: store, verifier: verifier)
        _ = try await begin(coordinator)
        let encoded = Data("encrypted-fixture".utf8).base64EncodedString()
        let separator = validWrappedPayload ? "\r\n" : "?"
        let value = String(encoded.prefix(8)) + separator + String(encoded.dropFirst(8)) + "\n"
        await coordinator.completeAuthorization(callbackURL: responseURL(payload: value))
        if validWrappedPayload {
            #expect(await coordinator.state == .authorized(.init(userID: 7, scopes: ["read", "write"])))
            #expect(await verifier.calls == 1)
            #expect(await store.recordedOperations() == [.load, .save])
        } else {
            #expect(await coordinator.state == .failed(.invalidCallback))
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

    @available(iOS 26.0, macOS 26.0, *)
    @Test(.timeLimit(.minutes(1)), arguments: [false, true])
    func concurrentSignOutCallersShareOneDeleteOutcome(deleteFails: Bool) async {
        let store = HeldSessionDeleteStore(token: "synthetic-credential", deleteFails: deleteFails)
        let revoker = SessionRevoker()
        let coordinator = CommunitySessionCoordinator(store: store, verifier: SessionVerifier(), revoker: revoker)
        await coordinator.restore()
        let first = await startSignOutImmediately(on: coordinator)
        await store.waitUntilDeleteEntered()
        let joined = await startSignOutImmediately(on: coordinator)
        #expect(await coordinator.state == .clearing)
        #expect(await store.deleteCount == 1)

        await store.releaseDelete()
        let expected: CommunitySessionCoordinator.SignOutOutcome = deleteFails ? .cleanupFailed : .signedOut
        #expect(await first.value == expected)
        #expect(await joined.value == expected)
        #expect(await coordinator.state == (deleteFails ? .failed(.cleanupFailed) : .signedOut))
        #expect(await store.deleteCount == 1)
        #expect(await store.hasCredential == deleteFails)
        #expect(await revoker.calls == 0)
    }

    @available(iOS 26.0, macOS 26.0, *)
    @Test(.timeLimit(.minutes(1)), arguments: [false, true], [false, true])
    func signOutReusesDeleteAlreadyStartedBySessionLifecycle(revoking: Bool, deleteFails: Bool) async throws {
        let store = HeldSessionDeleteStore(
            token: revoking ? "synthetic-credential" : nil,
            deleteFails: deleteFails,
            holdSave: !revoking
        )
        let revoker = SessionRevoker()
        let coordinator = CommunitySessionCoordinator(store: store, verifier: SessionVerifier(), revoker: revoker)
        let work: Task<Void, Never>
        if revoking {
            await coordinator.restore()
            work = Task { await coordinator.revokeConfirmedSession() }
        } else {
            _ = try await begin(coordinator)
            work = Task { await coordinator.completeAuthorization(callbackURL: responseURL()) }
            await store.waitUntilSaveEntered()
            await coordinator.cancelAuthorization()
            await store.releaseSave()
        }
        await store.waitUntilDeleteEntered()
        let signOut = await startSignOutImmediately(on: coordinator)
        #expect(await coordinator.state == .clearing)
        #expect(await store.deleteCount == 1)

        await store.releaseDelete()
        await work.value
        #expect(await signOut.value == (deleteFails ? .cleanupFailed : .signedOut))
        #expect(await coordinator.state == (deleteFails ? .failed(.cleanupFailed) : .signedOut))
        #expect(await store.deleteCount == 1)
        #expect(await store.hasCredential == deleteFails)
        #expect(await revoker.calls == (revoking ? 1 : 0))
        // A failed cleanup must not silently restore the retained credential.
        await coordinator.restore()
        #expect(await coordinator.state == (deleteFails ? .failed(.cleanupFailed) : .signedOut))
    }

    @available(iOS 26.0, macOS 26.0, *)
    private func startSignOutImmediately(
        on coordinator: isolated CommunitySessionCoordinator
    ) -> Task<CommunitySessionCoordinator.SignOutOutcome, Never> {
        // Inherit this actor's executor and run through the first suspension.
        // The caller can release its held dependency knowing sign-out has
        // entered the drain/join branch, without sleeps or private test hooks.
        Task.immediate {
            await coordinator.signOutOnDevice()
        }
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

    private func responseURL(host: String = "community", payload: String? = nil) -> URL {
        var parts = URLComponents()
        parts.scheme = "wanikani-fixture"
        parts.host = host
        parts.path = "/authorization"
        parts.queryItems = [URLQueryItem(name: "payload", value: payload ?? Data("encrypted-fixture".utf8).base64EncodedString())]
        return parts.url!
    }
}

private struct FixturePayloadDecryptor: CommunityAuthorizationPayloadDecrypting {
    let data: Data
    func decrypt(_ encryptedPayload: Data) throws -> Data {
        guard encryptedPayload == Data("encrypted-fixture".utf8) else {
            throw CommunitySessionFailure.invalidPayload
        }
        return data
    }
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

private actor HeldSessionDeleteStore: CommunityAuthSessionStore {
    private var token: String?
    private let deleteFails: Bool
    private let holdSave: Bool
    private var saveEntered = false
    private var deleteEntered = false
    private var saveEntryWaiter: CheckedContinuation<Void, Never>?
    private var deleteEntryWaiter: CheckedContinuation<Void, Never>?
    private var saveWaiter: CheckedContinuation<Void, Never>?
    private var deleteWaiter: CheckedContinuation<Void, Never>?
    private(set) var deleteCount = 0
    var hasCredential: Bool { token != nil }

    init(token: String?, deleteFails: Bool, holdSave: Bool = false) {
        self.token = token
        self.deleteFails = deleteFails
        self.holdSave = holdSave
    }

    func currentAuthToken() async -> String? { token }

    func saveAuthToken(_ token: String) async -> CommunityAuthSessionPersistenceOutcome {
        saveEntered = true
        saveEntryWaiter?.resume()
        saveEntryWaiter = nil
        if holdSave { await withCheckedContinuation { saveWaiter = $0 } }
        self.token = token
        return .saved
    }

    func deleteAuthToken() async throws -> CommunityAuthSessionPersistenceOutcome {
        deleteCount += 1
        // Only hold the first delete so a duplicate dispatch produces a direct
        // count failure instead of hanging the test on an unresumed continuation.
        if deleteCount == 1 {
            deleteEntered = true
            deleteEntryWaiter?.resume()
            deleteEntryWaiter = nil
            await withCheckedContinuation { deleteWaiter = $0 }
        }
        if deleteFails { throw CommunityAuthSessionPersistenceError.deleteFailed }
        token = nil
        return .deleted
    }

    func clearAccountData() async -> CommunityAuthSessionPersistenceOutcome {
        token = nil
        return .accountCleared
    }

    func waitUntilSaveEntered() async {
        if saveEntered { return }
        await withCheckedContinuation { saveEntryWaiter = $0 }
    }

    func waitUntilDeleteEntered() async {
        if deleteEntered { return }
        await withCheckedContinuation { deleteEntryWaiter = $0 }
    }

    func releaseSave() {
        saveWaiter?.resume()
        saveWaiter = nil
    }

    func releaseDelete() {
        deleteWaiter?.resume()
        deleteWaiter = nil
    }
}
