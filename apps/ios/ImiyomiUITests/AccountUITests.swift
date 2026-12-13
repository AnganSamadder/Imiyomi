import XCTest
import UIKit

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

    func testVerificationActionsHaveSeparateExpandedTargets() {
        let app = launchFixture("signedOut", presentationArguments: [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"
        ])
        openAccount(app)
        let action = app.buttons["authentication-continue"]
        let initialRow = app.secureTextFields["wanikani-api-token-field"].frame
        let initialAction = action.frame
        let origin = app.coordinate(withNormalizedOffset: .zero)
        XCTAssertTrue(initialAction.contains(CGPoint(x: initialRow.midX, y: initialAction.midY)))
        origin.withOffset(CGVector(
            dx: initialRow.midX - app.frame.minX,
            dy: initialAction.midY - app.frame.minY
        )).tap()
        let error = app.staticTexts["authentication-error"]
        XCTAssertTrue(error.waitForExistence(timeout: 5))
        XCTAssertEqual(error.label, "Enter your API token to continue.")
        let cancel = app.buttons["authentication-verification-cancel"]
        XCTAssertTrue(cancel.exists)
        XCTAssertEqual(cancel.label, "Cancel")
        XCTAssertEqual(action.label, "Continue")

        let row = app.secureTextFields["wanikani-api-token-field"].frame
        let cancelFrame = cancel.frame
        let actionFrame = action.frame
        let bodyFont = UIFont.preferredFont(
            forTextStyle: .body,
            compatibleWith: UITraitCollection(preferredContentSizeCategory: .large)
        )
        for button in [cancel, action] {
            let frame = button.frame
            XCTAssertGreaterThanOrEqual(frame.height, 44)
            XCTAssertGreaterThanOrEqual(frame.minX, row.minX)
            XCTAssertLessThanOrEqual(frame.maxX, row.maxX)
            XCTAssertTrue(frame.contains(CGPoint(x: row.midX, y: frame.midY)))
            let textWidth = (button.label as NSString).size(withAttributes: [.font: bodyFont]).width
            // Use twice the matching font's text width as a conservative text-only bound.
            XCTAssertGreaterThan(frame.maxX - 12, frame.minX + textWidth * 2 + 12)
        }
        XCTAssertEqual(cancelFrame.minX, actionFrame.minX, accuracy: 1)
        XCTAssertEqual(cancelFrame.maxX, actionFrame.maxX, accuracy: 1)
        XCTAssertLessThanOrEqual(cancelFrame.maxY, actionFrame.minY)

        origin.withOffset(CGVector(dx: actionFrame.maxX - 12 - app.frame.minX, dy: actionFrame.midY - app.frame.minY)).tap()
        XCTAssertTrue(error.exists, "Continue must not activate Cancel in the same row.")
        XCTAssertEqual(error.label, "Enter your API token to continue.")
        XCTAssertFalse(app.staticTexts["authentication-connected"].exists)
        origin.withOffset(CGVector(dx: cancelFrame.maxX - 12 - app.frame.minX, dy: cancelFrame.midY - app.frame.minY)).tap()
        XCTAssertFalse(error.exists, "Cancel must clear the error without activating Continue again.")
        XCTAssertFalse(app.staticTexts["authentication-connected"].exists)

        for _ in 0..<4 {
            if action.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(action.isHittable)
        let clearedRow = app.secureTextFields["wanikani-api-token-field"].frame
        let clearedAction = action.frame
        XCTAssertGreaterThanOrEqual(clearedAction.height, 44)
        XCTAssertGreaterThanOrEqual(clearedAction.minX, clearedRow.minX)
        XCTAssertLessThanOrEqual(clearedAction.maxX, clearedRow.maxX)
        XCTAssertTrue(clearedAction.contains(CGPoint(x: clearedRow.midX, y: clearedAction.midY)))
        let clearedTextWidth = (action.label as NSString).size(withAttributes: [.font: bodyFont]).width
        XCTAssertGreaterThan(clearedAction.maxX - 12, clearedAction.minX + clearedTextWidth * 2 + 12)
        origin.withOffset(CGVector(
            dx: clearedAction.maxX - 12 - app.frame.minX,
            dy: clearedAction.midY - app.frame.minY
        )).tap()
        XCTAssertTrue(error.waitForExistence(timeout: 5), "The expanded Continue target must create a new error.")
        XCTAssertEqual(error.label, "Enter your API token to continue.")
        XCTAssertFalse(app.staticTexts["authentication-connected"].exists)
    }

    func testCancelVerifiedReplacementKeepsAccount() {
        let app = launchFixture("connected")
        openAccount(app)
        enterToken("fixture-replacement-token", in: app, usingGo: true)
        let warning = app.alerts["Replace this API token?"]
        XCTAssertTrue(warning.waitForExistence(timeout: 5))
        XCTAssertTrue(warning.buttons["Replace Token and Clear Data"].exists)
        warning.buttons["Cancel"].tap()
        XCTAssertTrue(app.staticTexts["authentication-connected"].exists)
        XCTAssertEqual(app.secureTextFields["wanikani-api-token-field"].value as? String, "wk_xxxxxxxxx")
        assertFixtureIsolation(app)
    }

    func testUnfinishedWorkBlocksReplacementButAllowsDeliberateSignOut() {
        let app = launchFixture("unfinishedStudy")
        openAccount(app)
        enterToken("fixture-replacement-token", in: app)
        let warning = app.staticTexts["authentication-error"]
        XCTAssertTrue(warning.waitForExistence(timeout: 5))
        XCTAssertTrue(warning.label.contains("Saved work needs attention"))
        XCTAssertFalse(app.buttons["Replace Token and Clear Data"].exists)
        XCTAssertTrue(app.staticTexts["authentication-connected"].exists)
        app.buttons["authentication-verification-cancel"].tap()
        app.buttons["authentication-sign-out"].tap()
        let alert = app.alerts["Sign Out of Imiyomi?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        XCTAssertTrue(alert.staticTexts.containing(NSPredicate(format: "label CONTAINS 'Saved Work'")).firstMatch.exists)
        alert.buttons["Cancel"].tap()
        XCTAssertTrue(app.staticTexts["authentication-connected"].exists)
        app.buttons["authentication-sign-out"].tap()
        app.buttons["Sign Out and Clear Account Data"].tap()
        XCTAssertTrue(app.staticTexts["authentication-connected"].waitForNonExistence(timeout: 5))
        assertFixtureIsolation(app)
    }

    func testConnectSameTokenReplacementAndConfirmedSignOut() {
        let app = launchFixture("signedOut")
        openAccount(app)
        for token in ["fixture-initial-token", "fixture-initial-token", "fixture-replacement-token"] {
            enterToken(token, in: app)
            if token == "fixture-replacement-token" { confirmTokenReplacement(in: app) }
            waitForEnabled(app.buttons["authentication-continue"])
            XCTAssertTrue(app.staticTexts["authentication-connected"].exists)
            XCTAssertEqual(app.secureTextFields["wanikani-api-token-field"].value as? String, "wk_xxxxxxxxx")
        }
        app.buttons["authentication-sign-out"].tap()
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.staticTexts["authentication-connected"].exists)
        app.buttons["authentication-sign-out"].tap()
        app.buttons["Sign Out and Clear Account Data"].tap()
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
        confirmTokenReplacement(in: app)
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
        app.buttons["Sign Out and Clear Account Data"].tap()
        let recovery = app.staticTexts["authentication-transaction-error"]
        XCTAssertTrue(recovery.waitForExistence(timeout: 5))
        app.buttons["authentication-transaction-cancel"].tap()
        XCTAssertFalse(recovery.exists)
        XCTAssertTrue(app.staticTexts["authentication-connected"].exists)
        app.buttons["authentication-sign-out"].tap()
        app.buttons["Sign Out and Clear Account Data"].tap()
        XCTAssertFalse(app.staticTexts["authentication-connected"].exists)
    }

    func testSignOutCleanupFailureRetries() {
        let app = launchFixture("localFailureOnce")
        openAccount(app)
        app.buttons["authentication-sign-out"].tap()
        app.buttons["Sign Out and Clear Account Data"].tap()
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
