#if DEBUG
import XCTest
@testable import WaniKaniCore

@MainActor
final class FixtureCredentialFailureTests: XCTestCase {
    func testSaveFailureUsesOnlyVolatileStateAndFailsOnceAfterInitialLogin() {
        let clearer = FixtureClearProbe()
        let manager = AuthenticationManager.fixture(sessionManager: clearer, credentialFailure: .saveAfterInitialLogin)
        XCTAssertEqual(manager.login(apiKey: "fixture-original"), .authenticated(accountChanged: false))
        XCTAssertEqual(manager.login(apiKey: "fixture-replacement"), .failed(.credentialSave))
        XCTAssertTrue(manager.isAuthenticated)
        XCTAssertEqual(manager.apiToken, "fixture-original")
        XCTAssertEqual(clearer.count, 1)
        XCTAssertEqual(manager.login(apiKey: "fixture-replacement"), .authenticated(accountChanged: true))
        XCTAssertEqual(manager.apiToken, "fixture-replacement")
        XCTAssertEqual(clearer.count, 2)
    }

    func testDeleteFailureUsesOnlyVolatileStateAndRetainsCredentialUntilRetry() {
        let clearer = FixtureClearProbe()
        let manager = AuthenticationManager.fixture(sessionManager: clearer, credentialFailure: .deleteOnce)
        XCTAssertEqual(manager.login(apiKey: "fixture-original"), .authenticated(accountChanged: false))
        XCTAssertEqual(manager.logout(), .failed(.credentialDelete))
        XCTAssertTrue(manager.isAuthenticated)
        XCTAssertEqual(manager.apiToken, "fixture-original")
        XCTAssertEqual(clearer.count, 1)
        XCTAssertEqual(manager.logout(), .signedOut)
        XCTAssertFalse(manager.isAuthenticated)
        XCTAssertNil(manager.apiToken)
        XCTAssertEqual(clearer.count, 2)
    }
}

@MainActor
private final class FixtureClearProbe: SessionClearing {
    func blocksLogin(replacingCredential: Bool) -> Bool { false }

    private(set) var count = 0
    func clearSession() throws { count += 1 }
}
#endif
