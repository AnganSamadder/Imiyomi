import XCTest
@testable import WaniKaniCore

@MainActor
final class AuthenticationManagerTests: XCTestCase {
    func test_login_whenCredentialReadFails_doesNotRunCheckedAccountCleanup() {
        let credentials = AuthenticationCredentialStore()
        let session = AuthenticationSessionCleaner()
        let sut = AuthenticationManager(keychain: credentials, sessionManager: session)
        XCTAssertEqual(sut.login(apiKey: "wk_first_account"), .authenticated(accountChanged: false))
        credentials.failNextRetrieve = true
        var cleanupCallCount = 0

        let result = sut.login(apiKey: "wk_second_account", clearAccountState: {
            cleanupCallCount += 1
            throw TestSessionClearError.failed
        })

        XCTAssertEqual(result, .failed(.credentialRead))
        XCTAssertEqual(sut.transactionFailure, .credentialRead)
        XCTAssertEqual(cleanupCallCount, 0)
        XCTAssertEqual(session.clearCallCount, 0)
        XCTAssertEqual(credentials.saveCallCount, 1)
        XCTAssertEqual(credentials.deleteCallCount, 0)
        XCTAssertTrue(sut.isAuthenticated)
        XCTAssertEqual(sut.apiToken, "wk_first_account")
    }

    func test_login_whenCredentialIsUnchanged_doesNotRunCheckedAccountCleanup() {
        let credentials = AuthenticationCredentialStore()
        let session = AuthenticationSessionCleaner()
        let sut = AuthenticationManager(keychain: credentials, sessionManager: session)
        XCTAssertEqual(sut.login(apiKey: "wk_same_account"), .authenticated(accountChanged: false))
        var cleanupCallCount = 0

        let result = sut.login(apiKey: "wk_same_account", clearAccountState: {
            cleanupCallCount += 1
            throw TestSessionClearError.failed
        })

        XCTAssertEqual(result, .authenticated(accountChanged: false))
        XCTAssertNil(sut.transactionFailure)
        XCTAssertEqual(cleanupCallCount, 0)
        XCTAssertEqual(session.clearCallCount, 0)
        XCTAssertEqual(credentials.saveCallCount, 1)
        XCTAssertTrue(sut.isAuthenticated)
        XCTAssertEqual(sut.apiToken, "wk_same_account")
    }

    func test_login_whenNoPreviousCredential_doesNotRunCheckedAccountCleanup() {
        let credentials = AuthenticationCredentialStore()
        let session = AuthenticationSessionCleaner()
        let sut = AuthenticationManager(keychain: credentials, sessionManager: session)
        var cleanupCallCount = 0

        let result = sut.login(apiKey: "wk_first_account", clearAccountState: {
            cleanupCallCount += 1
            throw TestSessionClearError.failed
        })

        XCTAssertEqual(result, .authenticated(accountChanged: false))
        XCTAssertNil(sut.transactionFailure)
        XCTAssertEqual(cleanupCallCount, 0)
        XCTAssertEqual(session.clearCallCount, 0)
        XCTAssertEqual(credentials.saveCallCount, 1)
        XCTAssertTrue(sut.isAuthenticated)
        XCTAssertEqual(sut.apiToken, "wk_first_account")
    }

    func test_login_whenCheckedAccountCleanupFails_preservesIdentityAndRetriesBeforeSessionClear() {
        let credentials = AuthenticationCredentialStore()
        let session = AuthenticationSessionCleaner()
        let sut = AuthenticationManager(keychain: credentials, sessionManager: session)
        XCTAssertEqual(sut.login(apiKey: "wk_first_account"), .authenticated(accountChanged: false))
        var cleanupCallCount = 0

        let failed = sut.login(apiKey: "wk_second_account", clearAccountState: {
            cleanupCallCount += 1
            XCTAssertEqual(session.clearCallCount, 0)
            XCTAssertEqual(credentials.saveCallCount, 1)
            throw TestSessionClearError.failed
        })

        XCTAssertEqual(failed, .failed(.accountClear))
        XCTAssertEqual(sut.transactionFailure, .accountClear)
        XCTAssertTrue(sut.isAuthenticated)
        XCTAssertEqual(sut.apiToken, "wk_first_account")
        XCTAssertEqual(cleanupCallCount, 1)
        XCTAssertEqual(session.clearCallCount, 0)
        XCTAssertEqual(credentials.saveCallCount, 1)
        XCTAssertEqual(credentials.deleteCallCount, 0)

        let retried = sut.login(apiKey: "wk_second_account", clearAccountState: {
            cleanupCallCount += 1
            XCTAssertEqual(session.clearCallCount, 0, "Checked cleanup must precede session clearing on retry.")
            XCTAssertEqual(credentials.saveCallCount, 1, "The replacement credential must wait for cleanup.")
            XCTAssertEqual(sut.apiToken, "wk_first_account")
        })

        XCTAssertEqual(retried, .authenticated(accountChanged: true))
        XCTAssertNil(sut.transactionFailure)
        XCTAssertTrue(sut.isAuthenticated)
        XCTAssertEqual(sut.apiToken, "wk_second_account")
        XCTAssertEqual(cleanupCallCount, 2)
        XCTAssertEqual(session.clearCallCount, 1)
        XCTAssertEqual(credentials.saveCallCount, 2)
        XCTAssertEqual(credentials.deleteCallCount, 0)
    }

    func test_logout_whenCheckedAccountCleanupFails_preservesIdentityAndRetriesBeforeSessionClear() {
        let credentials = AuthenticationCredentialStore()
        let session = AuthenticationSessionCleaner()
        let sut = AuthenticationManager(keychain: credentials, sessionManager: session)
        XCTAssertEqual(sut.login(apiKey: "wk_test_token"), .authenticated(accountChanged: false))
        var cleanupCallCount = 0

        let failed = sut.logout(clearAccountState: {
            cleanupCallCount += 1
            XCTAssertEqual(session.clearCallCount, 0)
            XCTAssertEqual(credentials.deleteCallCount, 0)
            throw TestSessionClearError.failed
        })

        XCTAssertEqual(failed, .failed(.accountClear))
        XCTAssertEqual(sut.transactionFailure, .accountClear)
        XCTAssertTrue(sut.isAuthenticated)
        XCTAssertEqual(sut.apiToken, "wk_test_token")
        XCTAssertEqual(cleanupCallCount, 1)
        XCTAssertEqual(session.clearCallCount, 0)
        XCTAssertEqual(credentials.saveCallCount, 1)
        XCTAssertEqual(credentials.deleteCallCount, 0)

        let retried = sut.logout(clearAccountState: {
            cleanupCallCount += 1
            XCTAssertEqual(session.clearCallCount, 0, "Checked cleanup must precede session clearing on retry.")
            XCTAssertEqual(credentials.deleteCallCount, 0, "The credential must remain until cleanup succeeds.")
            XCTAssertEqual(sut.apiToken, "wk_test_token")
        })

        XCTAssertEqual(retried, .signedOut)
        XCTAssertNil(sut.transactionFailure)
        XCTAssertFalse(sut.isAuthenticated)
        XCTAssertNil(sut.apiToken)
        XCTAssertEqual(cleanupCallCount, 2)
        XCTAssertEqual(session.clearCallCount, 1)
        XCTAssertEqual(credentials.saveCallCount, 1)
        XCTAssertEqual(credentials.deleteCallCount, 1)
    }

    func test_login_whenReplacingCredential_clearsPreviousAccountSession() {
        let credentials = AuthenticationCredentialStore()
        let session = AuthenticationSessionCleaner()
        let sut = AuthenticationManager(keychain: credentials, sessionManager: session)
        sut.login(apiKey: "wk_first_account")

        sut.login(apiKey: "wk_second_account")

        XCTAssertTrue(sut.isAuthenticated)
        XCTAssertEqual(sut.apiToken, "wk_second_account")
        XCTAssertEqual(session.clearCallCount, 1)
    }

    func test_login_whenCredentialIsUnchanged_preservesAccountSession() {
        let credentials = AuthenticationCredentialStore()
        let session = AuthenticationSessionCleaner()
        let sut = AuthenticationManager(keychain: credentials, sessionManager: session)
        sut.login(apiKey: "wk_same_account")

        sut.login(apiKey: "wk_same_account")

        XCTAssertEqual(session.clearCallCount, 0)
    }

    func test_logout_deletesTokenAndClearsNativeAccountSession() {
        let credentials = AuthenticationCredentialStore()
        let session = AuthenticationSessionCleaner()
        let sut = AuthenticationManager(keychain: credentials, sessionManager: session)
        sut.login(apiKey: "wk_test_token")

        sut.logout()

        XCTAssertFalse(sut.isAuthenticated)
        XCTAssertNil(sut.apiToken)
        XCTAssertEqual(session.clearCallCount, 1)
    }

    func test_login_whenReplacementAccountClearFails_preservesExistingCredentialAndAuthentication() {
        let credentials = AuthenticationCredentialStore()
        let session = AuthenticationSessionCleaner()
        let sut = AuthenticationManager(keychain: credentials, sessionManager: session)
        XCTAssertEqual(sut.login(apiKey: "wk_first_account"), .authenticated(accountChanged: false))
        session.failNextClear = true

        let result = sut.login(apiKey: "wk_second_account")

        XCTAssertEqual(result, .failed(.accountClear))
        XCTAssertTrue(sut.isAuthenticated)
        XCTAssertEqual(sut.apiToken, "wk_first_account")
        XCTAssertEqual(credentials.saveCallCount, 1)
        XCTAssertEqual(session.clearCallCount, 1)
    }

    func test_login_whenCredentialReadFails_preservesExistingStateAndReportsRedactedFailure() {
        let credentials = AuthenticationCredentialStore()
        let session = AuthenticationSessionCleaner()
        let sut = AuthenticationManager(keychain: credentials, sessionManager: session)
        XCTAssertEqual(sut.login(apiKey: "wk_first_account"), .authenticated(accountChanged: false))
        credentials.failNextRetrieve = true

        let result = sut.login(apiKey: "wk_second_account")

        XCTAssertEqual(result, .failed(.credentialRead))
        XCTAssertEqual(sut.transactionFailure, .credentialRead)
        XCTAssertTrue(sut.isAuthenticated)
        XCTAssertEqual(sut.apiToken, "wk_first_account")
        XCTAssertEqual(session.clearCallCount, 0)
        XCTAssertEqual(credentials.saveCallCount, 1)
    }

    func test_login_whenReplacementCredentialSaveFails_preservesExistingCredentialAfterClear() {
        let credentials = AuthenticationCredentialStore()
        let session = AuthenticationSessionCleaner()
        let sut = AuthenticationManager(keychain: credentials, sessionManager: session)
        XCTAssertEqual(sut.login(apiKey: "wk_first_account"), .authenticated(accountChanged: false))
        credentials.failNextSave = true

        let result = sut.login(apiKey: "wk_second_account")

        XCTAssertEqual(result, .failed(.credentialSave))
        XCTAssertTrue(sut.isAuthenticated)
        XCTAssertEqual(sut.apiToken, "wk_first_account")
        XCTAssertEqual(session.clearCallCount, 1)
    }

    func test_logout_whenAccountClearFails_preservesCredentialAndAuthenticatedStateForRetry() {
        let credentials = AuthenticationCredentialStore()
        let session = AuthenticationSessionCleaner()
        let sut = AuthenticationManager(keychain: credentials, sessionManager: session)
        sut.login(apiKey: "wk_test_token")
        session.failNextClear = true

        let result = sut.logout()

        XCTAssertEqual(result, .failed(.accountClear))
        XCTAssertTrue(sut.isAuthenticated)
        XCTAssertEqual(sut.apiToken, "wk_test_token")
        XCTAssertEqual(credentials.deleteCallCount, 0)
    }

    func test_logout_whenCredentialDeleteFails_preservesAuthenticatedStateAndRetriesIdempotently() {
        let credentials = AuthenticationCredentialStore()
        let session = AuthenticationSessionCleaner()
        let sut = AuthenticationManager(keychain: credentials, sessionManager: session)
        sut.login(apiKey: "wk_test_token")
        credentials.failNextDelete = true

        XCTAssertEqual(sut.logout(), .failed(.credentialDelete))
        XCTAssertTrue(sut.isAuthenticated)
        XCTAssertEqual(sut.apiToken, "wk_test_token")

        XCTAssertEqual(sut.logout(), .signedOut)
        XCTAssertFalse(sut.isAuthenticated)
        XCTAssertNil(sut.apiToken)
        XCTAssertEqual(credentials.deleteCallCount, 2)
    }
}

private final class AuthenticationCredentialStore: CredentialStoring {
    private var values: [String: String] = [:]
    var failNextSave = false
    var failNextRetrieve = false
    var failNextDelete = false
    private(set) var saveCallCount = 0
    private(set) var deleteCallCount = 0

    func save(_ string: String, forKey key: String) throws {
        saveCallCount += 1
        if failNextSave {
            failNextSave = false
            throw KeychainError.unexpectedStatus(-1)
        }
        values[key] = string
    }
    func retrieveString(forKey key: String) throws -> String {
        if failNextRetrieve {
            failNextRetrieve = false
            throw KeychainError.unexpectedStatus(-1)
        }
        guard let value = values[key] else { throw KeychainError.itemNotFound }
        return value
    }
    func delete(forKey key: String) throws {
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
    private(set) var clearCallCount = 0
    var failNextClear = false

    func clearSession() throws {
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
