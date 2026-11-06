import XCTest

@MainActor
final class RecoverySignOutUITests: XCTestCase {
    private var application: XCUIApplication?

    override func setUpWithError() throws {
        continueAfterFailure = false
        executionTimeAllowance = 180
    }

    override func tearDownWithError() throws { application?.terminate() }

    func testSyncRecoveryRequiresConfirmationBeforeClearingAccount() {
        let app = launchRecovery()
        exerciseConfirmation("authentication-sync-sign-out", in: app)
    }

    func testCachedReaderRequiresConfirmationAtLargerText() {
        let app = launchRecovery(largerText: true)
        let enter = app.buttons["authentication-cached-continue"]
        reveal(enter, in: app)
        XCTAssertTrue(enter.isEnabled)
        enter.tap()
        XCTAssertTrue(app.otherElements["cached-read-only-root"].waitForExistence(timeout: 5))
        exerciseConfirmation("cached-sign-out", in: app)
    }

    private func launchRecovery(largerText: Bool = false) -> XCUIApplication {
        let app = UITestApplicationFactory.make()
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated", "-FixtureAccountScenario", "offline",
            "-FixtureResetPersistentState", "-FixtureCachedManifestState", "fresh"
        ]
        if largerText {
            app.launchArguments += [
                "-darkModeEnabled", "YES", "-UIPreferredContentSizeCategoryName",
                "UICTContentSizeCategoryAccessibilityXXXL"
            ]
        }
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        application = app
        app.launch()
        XCTAssertTrue(app.buttons["authentication-sync-retry"].waitForExistence(timeout: 10))
        return app
    }

    private func exerciseConfirmation(_ identifier: String, in app: XCUIApplication) {
        let signOut = app.buttons[identifier]
        reveal(signOut, in: app)
        signOut.tap()
        let confirmation = app.alerts["Sign Out of WaniKani?"]
        XCTAssertTrue(confirmation.waitForExistence(timeout: 3))
        XCTAssertTrue(confirmation.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "App preferences will stay on this device.")
        ).firstMatch.exists)
        confirmation.buttons["Cancel"].tap()
        XCTAssertFalse(app.secureTextFields["wanikani-api-token-field"].exists)
        XCTAssertTrue(signOut.exists)
        signOut.tap()
        XCTAssertTrue(confirmation.waitForExistence(timeout: 3))
        confirmation.buttons["Sign Out and Clear Account Data"].tap()
        XCTAssertTrue(app.secureTextFields["wanikani-api-token-field"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.otherElements["cached-read-only-root"].exists)
        XCTAssertFalse(app.buttons["authentication-cached-continue"].exists)
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        XCTAssertTrue(element.waitForExistence(timeout: 5))
        for _ in 0..<20 where !element.isHittable { app.swipeUp() }
        XCTAssertTrue(element.isHittable)
    }
}
