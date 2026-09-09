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

        sut.login(apiKey: "wk_same_account")

        #expect(session.clearCallCount == 0)
    }

    @Test
    func test_logout_deletesTokenAndClearsNativeAccountSession() {
        let credentials = AuthenticationCredentialStore()
        let session = AuthenticationSessionCleaner()
        let sut = AuthenticationManager(keychain: credentials, sessionManager: session)
        sut.login(apiKey: "wk_test_token")

        sut.logout()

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

        let result = sut.login(apiKey: "wk_second_account")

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

        let result = isLogout ? sut.logout() : sut.login(apiKey: "fixture-second")

        #expect(result == (isLogout ? .signedOut : .authenticated(accountChanged: true)))
        #expect(events.values == (isLogout ? ["clear", "delete"] : ["read", "clear", "save"]))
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
