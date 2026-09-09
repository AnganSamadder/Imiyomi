import XCTest

@MainActor
final class AccountUITests: FixtureUITestCase {
    func testBlankInvalidAndGoSubmission() {
        let app = launchFixture("signedOut")
        openAccount(app)
        app.buttons["authentication-continue"].tap()
        let error = app.staticTexts["authentication-error"]
        XCTAssertTrue(error.waitForExistence(timeout: 5))
        XCTAssertEqual(error.label, "Enter your API token to continue.")
        enterToken("invalid-token", in: app, usingGo: true)
        XCTAssertTrue(error.waitForExistence(timeout: 5))
        XCTAssertEqual(error.label, "That token isn’t valid. Check it in WaniKani and try again.")
        XCTAssertFalse(app.staticTexts["authentication-connected"].exists)
        app.buttons["authentication-verification-cancel"].tap()
        XCTAssertFalse(error.exists, error.exists ? error.label : "No verification error")
        enterToken("fixture-valid-token", in: app, usingGo: true)
        XCTAssertTrue(app.staticTexts["authentication-connected"].waitForExistence(timeout: 5))
    }

    func testConnectSameTokenReplacementAndConfirmedSignOut() {
        let app = launchFixture("signedOut")
        openAccount(app)
        for token in ["fixture-initial-token", "fixture-initial-token", "fixture-replacement-token"] {
            enterToken(token, in: app)
            waitForEnabled(app.buttons["authentication-continue"])
            XCTAssertTrue(app.staticTexts["authentication-connected"].exists)
            XCTAssertEqual(app.secureTextFields["wanikani-api-token-field"].value as? String, "wk_xxxxxxxxx")
        }
        app.buttons["authentication-sign-out"].tap()
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.staticTexts["authentication-connected"].exists)
        app.buttons["authentication-sign-out"].tap()
        app.buttons["Sign Out and Remove Token"].tap()
        XCTAssertFalse(app.staticTexts["authentication-connected"].exists)
        backToKana(app)
        app.buttons["kana-chart-open-button"].tap()
        XCTAssertTrue(app.buttons["review-kana-あ"].waitForExistence(timeout: 5))
    }

    func testOfflineAndServerFailuresRetryWithoutLeavingAccount() {
        for (scenario, message) in [
            ("offlineOnce", "You appear to be offline. Reconnect and try again."),
            ("serverErrorOnce", "WaniKani’s servers couldn’t verify the token (error 503). Try again in a moment.")
        ] {
            let app = launchFixture(scenario)
            openAccount(app)
            enterToken("fixture-valid-token", in: app)
            let error = app.staticTexts["authentication-error"]
            XCTAssertTrue(error.waitForExistence(timeout: 5))
            XCTAssertEqual(error.label, message)
            XCTAssertFalse(app.staticTexts["authentication-connected"].exists)
            app.buttons["authentication-continue"].tap()
            XCTAssertTrue(app.staticTexts["authentication-connected"].waitForExistence(timeout: 5))
            finishFixture()
        }
    }

    func testRateLimitSurvivesCancelAndReopeningThenAllowsRetry() {
        let app = launchFixture("rateLimitedOnce")
        openAccount(app)
        enterToken("fixture-valid-token", in: app)
        XCTAssertTrue(app.staticTexts["authentication-error"].waitForExistence(timeout: 5))
        let action = app.buttons["authentication-continue"]
        XCTAssertFalse(action.isEnabled)
        XCTAssertTrue(action.label.hasPrefix("Try Again in "))
        app.buttons["authentication-verification-cancel"].tap()
        backToKana(app)
        openAccount(app)
        XCTAssertFalse(action.isEnabled)
        XCTAssertTrue(action.label.hasPrefix("Try Again in "))
        waitForEnabled(action, timeout: 20)
        XCTAssertEqual(action.label, "Continue")
        enterToken("fixture-valid-token", in: app)
        XCTAssertTrue(app.staticTexts["authentication-connected"].waitForExistence(timeout: 5))
    }

    func testBackDuringVerificationCancelsAndClearsDraft() {
        let app = launchFixture("suspended")
        openAccount(app)
        enterToken("fixture-valid-token", in: app)
        XCTAssertFalse(app.buttons["authentication-continue"].isEnabled)
        XCTAssertFalse(app.secureTextFields["wanikani-api-token-field"].isEnabled)
        backToKana(app)
        openAccount(app)
        XCTAssertTrue(app.buttons["authentication-continue"].isEnabled)
        XCTAssertEqual(app.secureTextFields["wanikani-api-token-field"].value as? String, "wk_xxxxxxxxx")
        XCTAssertFalse(app.staticTexts["authentication-connected"].exists)
        XCTAssertFalse(app.staticTexts["authentication-error"].exists)
    }

    func testReplacementCleanupFailureRetries() {
        let app = launchFixture("localFailureOnce")
        openAccount(app)
        enterToken("fixture-replacement-token", in: app)
        let recovery = app.staticTexts["authentication-transaction-error"]
        XCTAssertTrue(recovery.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["authentication-connected"].exists)
        app.buttons["authentication-transaction-retry"].tap()
        XCTAssertFalse(recovery.exists)
        XCTAssertTrue(app.staticTexts["authentication-connected"].exists)
        XCTAssertEqual(app.secureTextFields["wanikani-api-token-field"].value as? String, "wk_xxxxxxxxx")
    }

    func testSignOutCleanupFailureCancelAndNewAttempt() {
        let app = launchFixture("localFailureOnce")
        openAccount(app)
        app.buttons["authentication-sign-out"].tap()
        app.buttons["Sign Out and Remove Token"].tap()
        let recovery = app.staticTexts["authentication-transaction-error"]
        XCTAssertTrue(recovery.waitForExistence(timeout: 5))
        app.buttons["authentication-transaction-cancel"].tap()
        XCTAssertFalse(recovery.exists)
        XCTAssertTrue(app.staticTexts["authentication-connected"].exists)
        app.buttons["authentication-sign-out"].tap()
        app.buttons["Sign Out and Remove Token"].tap()
        XCTAssertFalse(app.staticTexts["authentication-connected"].exists)
    }

    func testSignOutCleanupFailureRetries() {
        let app = launchFixture("localFailureOnce")
        openAccount(app)
        app.buttons["authentication-sign-out"].tap()
        app.buttons["Sign Out and Remove Token"].tap()
        XCTAssertTrue(app.staticTexts["authentication-transaction-error"].waitForExistence(timeout: 5))
        app.buttons["authentication-transaction-retry"].tap()
        XCTAssertFalse(app.staticTexts["authentication-transaction-error"].exists)
        XCTAssertFalse(app.staticTexts["authentication-connected"].exists)
    }

    func testLargestTextAccountAccessibility() throws {
        let app = launchFixture("connected", presentationArguments: [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ])
        openAccount(app, requiresVisibleTokenField: false)
        XCTAssertTrue(app.staticTexts["authentication-connected"].exists)
        try app.performAccessibilityAudit()
        let token = app.secureTextFields["wanikani-api-token-field"]
        for _ in 0..<8 {
            if token.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(token.isHittable, "Token entry must remain reachable at maximum text size.")
        try app.performAccessibilityAudit()
    }
    // Diagnostic only: preserves the existing two-audit regression unchanged.
    func testTokenSectionFullAuditFromFreshLaunch() throws {
        let app = launchFixture("connected", presentationArguments: [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ])
        openAccount(app, requiresVisibleTokenField: false)
        let token = app.secureTextFields["wanikani-api-token-field"]
        for _ in 0..<8 {
            if token.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(token.isHittable, "Token entry must remain reachable at maximum text size.")
        try app.performAccessibilityAudit()
    }

}
