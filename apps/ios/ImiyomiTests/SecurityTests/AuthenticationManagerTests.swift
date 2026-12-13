import Testing
@testable import WaniKaniCore

@MainActor
struct AuthenticationManagerTests {
    @Test
    func test_login_whenReplacingCredential_clearsPreviousAccountSession() {
        let credentials = AuthenticationCredentialStore()
        let session = AuthenticationSessionCleaner()
        let sut = AuthenticationManager(keychain: credentials, sessionManager: session)
        sut.login(apiKey: "wk_first_account")

        sut.login(apiKey: "wk_second_account")

        #expect(sut.isAuthenticated == true)
        #expect(sut.apiToken == "wk_second_account")
        #expect(session.clearCallCount == 1)
    }

    @Test
    func test_login_whenCredentialIsUnchanged_preservesAccountSession() {
        let credentials = AuthenticationCredentialStore()
        let session = AuthenticationSessionCleaner()
        let sut = AuthenticationManager(keychain: credentials, sessionManager: session)
        sut.login(apiKey: "wk_same_account")

        let result = sut.login(apiKey: "wk_same_account") {
            Issue.record("An unchanged credential must not clear account state")
            throw TestSessionClearError.failed
        }

        #expect(result == .authenticated(accountChanged: false))
        #expect(sut.transactionFailure == nil)
        #expect(session.clearCallCount == 0)
        #expect(credentials.saveCallCount == 1)
        #expect(sut.apiToken == "wk_same_account")
    }

    @Test
    func test_logout_deletesTokenAndClearsNativeAccountSession() {
        let credentials = AuthenticationCredentialStore()
        let session = AuthenticationSessionCleaner()
        let sut = AuthenticationManager(keychain: credentials, sessionManager: session)
        let performer: any AuthenticationTransactionPerforming = sut
        #expect(performer.login(apiKey: "wk_test_token") == .authenticated(accountChanged: false))

        #expect(performer.logout() == .signedOut)

        #expect(sut.isAuthenticated == false)
        #expect(sut.apiToken == nil)
        #expect(session.clearCallCount == 1)
    }

    @Test
    func test_login_whenReplacementAccountClearFails_preservesExistingCredentialAndAuthentication() {
        let credentials = AuthenticationCredentialStore()
        let session = AuthenticationSessionCleaner()
        let sut = AuthenticationManager(keychain: credentials, sessionManager: session)
        #expect(sut.login(apiKey: "wk_first_account") == .authenticated(accountChanged: false))
        session.failNextClear = true

        let result = sut.login(apiKey: "wk_second_account")

        #expect(result == .failed(.accountClear))
        #expect(sut.isAuthenticated == true)
        #expect(sut.apiToken == "wk_first_account")
        #expect(credentials.saveCallCount == 1)
        #expect(session.clearCallCount == 1)
    }

    @Test
    func test_login_whenCredentialReadFails_preservesExistingStateAndReportsRedactedFailure() {
        let credentials = AuthenticationCredentialStore()
        let session = AuthenticationSessionCleaner()
        let sut = AuthenticationManager(keychain: credentials, sessionManager: session)
        #expect(sut.login(apiKey: "wk_first_account") == .authenticated(accountChanged: false))
        credentials.failNextRetrieve = true

        let result = sut.login(apiKey: "wk_second_account") {
            Issue.record("A failed credential read must not clear account state")
            throw TestSessionClearError.failed
        }

        #expect(result == .failed(.credentialRead))
        #expect(sut.transactionFailure == .credentialRead)
        #expect(sut.isAuthenticated == true)
        #expect(sut.apiToken == "wk_first_account")
        #expect(session.clearCallCount == 0)
        #expect(credentials.saveCallCount == 1)
    }

    @Test
    func test_login_whenReplacementCredentialSaveFails_preservesExistingCredentialAfterClear() {
        let credentials = AuthenticationCredentialStore()
        let session = AuthenticationSessionCleaner()
        let sut = AuthenticationManager(keychain: credentials, sessionManager: session)
        #expect(sut.login(apiKey: "wk_first_account") == .authenticated(accountChanged: false))
        credentials.failNextSave = true

        let result = sut.login(apiKey: "wk_second_account")

        #expect(result == .failed(.credentialSave))
        #expect(sut.isAuthenticated == true)
        #expect(sut.apiToken == "wk_first_account")
        #expect(session.clearCallCount == 1)
    }

    @Test
    func test_logout_whenAccountClearFails_preservesCredentialAndAuthenticatedStateForRetry() {
        let credentials = AuthenticationCredentialStore()
        let session = AuthenticationSessionCleaner()
        let sut = AuthenticationManager(keychain: credentials, sessionManager: session)
        sut.login(apiKey: "wk_test_token")
        session.failNextClear = true

        let result = sut.logout()

        #expect(result == .failed(.accountClear))
        #expect(sut.isAuthenticated == true)
        #expect(sut.apiToken == "wk_test_token")
        #expect(credentials.deleteCallCount == 0)
    }

    @Test
    func test_logout_whenCredentialDeleteFails_preservesAuthenticatedStateAndRetriesIdempotently() {
        let credentials = AuthenticationCredentialStore()
        let session = AuthenticationSessionCleaner()
        let sut = AuthenticationManager(keychain: credentials, sessionManager: session)
        sut.login(apiKey: "wk_test_token")
        credentials.failNextDelete = true

        #expect(sut.logout() == .failed(.credentialDelete))
        #expect(sut.isAuthenticated == true)
        #expect(sut.apiToken == "wk_test_token")

        #expect(sut.logout() == .signedOut)
        #expect(sut.isAuthenticated == false)
        #expect(sut.apiToken == nil)
        #expect(credentials.deleteCallCount == 2)
    }
    @Test
    func test_checkLoginStatus_whenReadFails_isFailClosed() {
        let credentials = AuthenticationCredentialStore()
        let sut = AuthenticationManager(keychain: credentials, sessionManager: AuthenticationSessionCleaner())
        sut.login(apiKey: "fixture-token")
        credentials.failNextRetrieve = true

        #expect(sut.checkLoginStatus() == .failed(.credentialRead))
        #expect(sut.isAuthenticated == false)
        #expect(sut.transactionFailure == .credentialRead)
        #expect(sut.apiToken == "fixture-token")
        #expect(sut.checkLoginStatus() == .authenticated(accountChanged: false))
        #expect(sut.transactionFailure == nil)
    }

    @Test
    func test_login_whenInitialSaveFails_remainsSignedOut() {
        let credentials = AuthenticationCredentialStore()
        let session = AuthenticationSessionCleaner()
        let sut = AuthenticationManager(keychain: credentials, sessionManager: session)
        credentials.failNextSave = true

        #expect(sut.login(apiKey: "fixture-token") == .failed(.credentialSave))
        #expect(sut.isAuthenticated == false)
        #expect(sut.apiToken == nil)
        #expect(session.clearCallCount == 0)
        sut.clearTransactionFailure()
        #expect(sut.transactionFailure == nil)
    }

    @Test(arguments: [false, true])
    func test_accountMutation_clearsBeforeCredentialWrite(isLogout: Bool) {
        let events = AuthenticationEvents()
        let credentials = AuthenticationCredentialStore(events: events)
        let session = AuthenticationSessionCleaner(events: events)
        let sut = AuthenticationManager(keychain: credentials, sessionManager: session)
        sut.login(apiKey: "fixture-first")
        events.values = []

        let cleanup: @MainActor () throws -> Void = { events.values.append("checked-clear") }
        let result = isLogout
            ? sut.logout(clearAccountState: cleanup)
            : sut.login(apiKey: "fixture-second", clearAccountState: cleanup)

        #expect(result == (isLogout ? .signedOut : .authenticated(accountChanged: true)))
        #expect(events.values == (isLogout
            ? ["checked-clear", "clear", "delete"]
            : ["read", "checked-clear", "clear", "save"]))
    }

    @Test
    func firstLoginSkipsCheckedAccountCleanup() {
        let credentials = AuthenticationCredentialStore()
        let session = AuthenticationSessionCleaner()
        let sut = AuthenticationManager(keychain: credentials, sessionManager: session)

        let result = sut.login(apiKey: "fixture-first") {
            Issue.record("A first login must not clear account state")
            throw TestSessionClearError.failed
        }

        #expect(result == .authenticated(accountChanged: false))
        #expect(sut.transactionFailure == nil)
        #expect(sut.isAuthenticated == true)
        #expect(sut.apiToken == "fixture-first")
        #expect(session.clearCallCount == 0)
        #expect(credentials.saveCallCount == 1)
    }

    @Test(arguments: [false, true])
    func checkedCleanupFailurePreservesIdentityUntilRetry(isLogout: Bool) throws {
        let events = AuthenticationEvents()
        let credentials = AuthenticationCredentialStore(events: events)
        let session = AuthenticationSessionCleaner(events: events)
        let sut = AuthenticationManager(keychain: credentials, sessionManager: session)
        try #require(sut.login(apiKey: "fixture-first") == .authenticated(accountChanged: false))
        events.values = []
        let failingCleanup: @MainActor () throws -> Void = {
            events.values.append("checked-clear")
            throw TestSessionClearError.failed
        }

        let failed = isLogout
            ? sut.logout(clearAccountState: failingCleanup)
            : sut.login(apiKey: "fixture-second", clearAccountState: failingCleanup)

        #expect(failed == .failed(.accountClear))
        #expect(sut.transactionFailure == .accountClear)
        #expect(sut.isAuthenticated == true)
        #expect(events.values == (isLogout ? ["checked-clear"] : ["read", "checked-clear"]))
        #expect(sut.apiToken == "fixture-first")
        #expect(session.clearCallCount == 0)
        #expect(credentials.saveCallCount == 1)
        #expect(credentials.deleteCallCount == 0)
        events.values = []
        let successfulCleanup: @MainActor () throws -> Void = { events.values.append("checked-clear") }

        let retried = isLogout
            ? sut.logout(clearAccountState: successfulCleanup)
            : sut.login(apiKey: "fixture-second", clearAccountState: successfulCleanup)

        #expect(retried == (isLogout ? .signedOut : .authenticated(accountChanged: true)))
        #expect(sut.transactionFailure == nil)
        #expect(sut.isAuthenticated == (isLogout == false))
        #expect(events.values == (isLogout
            ? ["checked-clear", "clear", "delete"]
            : ["read", "checked-clear", "clear", "save"]))
        #expect(sut.apiToken == (isLogout ? nil : "fixture-second"))
        #expect(session.clearCallCount == 1)
        #expect(credentials.saveCallCount == (isLogout ? 1 : 2))
        #expect(credentials.deleteCallCount == (isLogout ? 1 : 0))
    }

    #if DEBUG
    @Test
    func test_fixtureFactory_isIndependentAndUsesTransactionCleanup() {
        let firstSession = AuthenticationSessionCleaner()
        let first = AuthenticationManager.fixture(sessionManager: firstSession)
        let secondSession = AuthenticationSessionCleaner()
        let second = AuthenticationManager.fixture(sessionManager: secondSession)
        #expect(first.isAuthenticated == false)
        #expect(second.isAuthenticated == false)
        #expect(first.login(apiKey: "fixture-first") == .authenticated(accountChanged: false))
        #expect(second.apiToken == nil)
        firstSession.failNextClear = true
        #expect(first.login(apiKey: "fixture-replacement") == .failed(.accountClear))
        #expect(first.apiToken == "fixture-first")
        #expect(first.isAuthenticated == true)
        #expect(first.logout() == .signedOut)
        #expect(first.apiToken == nil)
        #expect(secondSession.clearCallCount == 0)
    }
    #endif

}

private final class AuthenticationEvents {
    var values: [String] = []
}

private final class AuthenticationCredentialStore: CredentialStoring {
    private let events: AuthenticationEvents

    init(events: AuthenticationEvents = AuthenticationEvents()) {
        self.events = events
    }

    private var values: [String: String] = [:]
    var failNextSave = false
    var failNextRetrieve = false
    var failNextDelete = false
    private(set) var saveCallCount = 0
    private(set) var deleteCallCount = 0

    func save(_ string: String, forKey key: String) throws {
        events.values.append("save")
        saveCallCount += 1
        if failNextSave {
            failNextSave = false
            throw KeychainError.unexpectedStatus(-1)
        }
        values[key] = string
    }
    func retrieveString(forKey key: String) throws -> String {
        events.values.append("read")
        if failNextRetrieve {
            failNextRetrieve = false
            throw KeychainError.unexpectedStatus(-1)
        }
        guard let value = values[key] else { throw KeychainError.itemNotFound }
        return value
    }
    func delete(forKey key: String) throws {
        events.values.append("delete")
        deleteCallCount += 1
        if failNextDelete {
            failNextDelete = false
            throw KeychainError.unexpectedStatus(-1)
        }
        values.removeValue(forKey: key)
    }
}

@MainActor
private final class AuthenticationSessionCleaner: SessionClearing {
    func blocksLogin(replacingCredential: Bool) -> Bool { false }

    private let events: AuthenticationEvents

    init(events: AuthenticationEvents = AuthenticationEvents()) {
        self.events = events
    }

    private(set) var clearCallCount = 0
    var failNextClear = false

    func clearSession() throws {
        events.values.append("clear")
        clearCallCount += 1
        if failNextClear {
            failNextClear = false
            throw TestSessionClearError.failed
        }
    }
}

private enum TestSessionClearError: Error {
    case failed
}
