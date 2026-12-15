import XCTest

@MainActor
final class AccountTransitionUITests: FixtureUITestCase {
    private let currentToken = "fixture-account-token"
    private let replacementToken = "fixture-replacement-token"

    func testSampleKeyUsesNormalSignInWithoutSpendingAVerificationAttempt() throws {
        let app = UITestApplicationFactory.make(authenticationState: "onboarding")
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountScenario", "activeMidLevel",
            "-FixtureResetPersistentState", "-FixtureTokenValidatorFailureOnce", "offline"
        ]
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launchEnvironment["IMIYOMI_EPHEMERAL_FIXTURE"] = "1"
        app.launch()
        defer { app.terminate() }

        let connect = app.buttons["onboarding-connect-account"]
        XCTAssertTrue(connect.waitForExistence(timeout: 5))
        connect.tap()
        let field = app.secureTextFields["wanikani-api-token-field"]
        let guidance = app.staticTexts["authentication-sample-key"]
        reveal(guidance, in: app)
        XCTAssertTrue(guidance.label.contains("imiyomi-demo"))
        let capture = XCTAttachment(screenshot: app.screenshot())
        capture.name = "Public sample key at sign-in"
        capture.lifetime = .keepAlways
        add(capture)
        try app.performAccessibilityAudit(for: [.contrast, .textClipped])
        submit("imiyomi-demo", in: app)
        let exit = app.buttons["sample-account-exit"]
        XCTAssertTrue(exit.waitForExistence(timeout: 8))
        XCTAssertTrue(app.tabBars.buttons["Today"].exists)
        XCTAssertFalse(app.alerts["Replace this API token?"].exists)
        exit.tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["authentication-connected"].exists)
        XCTAssertFalse(app.tabBars.buttons["Today"].exists)
        XCTAssertEqual(field.value as? String ?? "", field.placeholderValue ?? "")

        // The isolated validator's first attempt is still unspent.
        submit(currentToken, in: app)
        let error = app.staticTexts["authentication-error"]
        XCTAssertTrue(error.waitForExistence(timeout: 5))
        XCTAssertTrue(error.label.contains("offline"))
        XCTAssertFalse(app.tabBars.buttons["Today"].exists)
    }

    func testSampleKeyButtonOpensFreshSessionAtLargerTextAndLeavesSignInOnRelaunch() throws {
        let app = UITestApplicationFactory.make(authenticationState: "signedOut", appearance: .dark)
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountScenario", "activeMidLevel", "-FixtureResetPersistentState",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"
        ]
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launch()
        defer { app.terminate() }

        let guidance = app.staticTexts["authentication-sample-key"]
        reveal(guidance, in: app)
        let capture = XCTAttachment(screenshot: app.screenshot())
        capture.name = "Public sample key at larger text in dark appearance"
        capture.lifetime = .keepAlways
        add(capture)
        try app.performAccessibilityAudit(for: [.contrast, .textClipped])
        let field = app.secureTextFields["wanikani-api-token-field"]
        reveal(field, in: app)
        field.tap()
        field.typeText("IMIYOMI-DEMO")
        let open = app.buttons["authentication-continue"]
        XCTAssertTrue(open.waitForExistence(timeout: 5))
        // At accessibility sizes a full-screen swipe can start on the keyboard.
        // Drag the visible instructions above the focused field instead.
        let keyboard = app.keyboards.firstMatch
        if !open.isHittable || (keyboard.exists && open.frame.intersects(keyboard.frame)) {
            let start = field.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: 40, dy: -40))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -150)),
                        withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        XCTAssertTrue(open.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertEqual(open.label, "Open sample account")
        let buttonCapture = XCTAttachment(screenshot: app.screenshot())
        buttonCapture.name = "Sample key action at larger text"
        buttonCapture.lifetime = .keepAlways
        add(buttonCapture)
        open.tap()
        XCTAssertTrue(app.buttons["sample-account-exit"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.tabBars.buttons["Today"].exists)
        app.terminate()
        app.launchArguments.removeAll { $0 == "-FixtureResetPersistentState" }
        app.launch()
        XCTAssertTrue(field.waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["sample-account-exit"].exists)
        XCTAssertFalse(app.tabBars.buttons["Today"].exists)
    }

    func testSampleKeyCannotReplaceAccountOrClearPendingReview() {
        let app = launchAuthentication(
            scenario: "pendingMutation", extraArguments: ["-UITestScenario", "reviewVocabulary"]
        )
        defer { app.terminate() }
        XCTAssertFalse(app.staticTexts["authentication-sample-key"].exists)
        submit("imiyomi-demo", in: app)
        let error = app.staticTexts["authentication-error"]
        XCTAssertTrue(error.waitForExistence(timeout: 5))
        XCTAssertTrue(error.label.localizedCaseInsensitiveContains("sample"))
        XCTAssertFalse(app.alerts["Replace this API token?"].exists)
        XCTAssertFalse(app.buttons["sample-account-exit"].exists)
        assertUnchangedToken(currentToken, in: app)
        assertReplacementBlocked(in: app)
    }

    func testCancelVerifiedReplacementKeepsAccount() {
        let app = launchAuthentication()
        defer { app.terminate() }

        submit(replacementToken, in: app)
        let warning = app.alerts["Replace this API token?"]
        XCTAssertTrue(warning.waitForExistence(timeout: 5))
        XCTAssertTrue(warning.buttons["Replace Token and Clear Data"].exists)
        warning.buttons["Cancel"].tap()
        XCTAssertTrue(warning.waitForNonExistence(timeout: 5))
        assertConnectedWithEmptyDraft(in: app)
        assertUnchangedToken(currentToken, in: app)
    }

    func testConfirmedReplacementAcceptsNewTokenAndAllowsCleanSignOut() {
        let app = launchAuthentication()
        defer { app.terminate() }

        submit(replacementToken, in: app)
        confirmTokenReplacement(in: app)
        assertReplacementCommitted(in: app)
        confirmSignOut(in: app)
    }

    func testReplacementCleanupFailureRetriesVerifiedToken() {
        let app = launchAuthentication(extraArguments: ["-FixtureAuthenticationLoginFailureOnce", "accountClear"])
        defer { app.terminate() }

        submit(replacementToken, in: app)
        confirmTokenReplacement(in: app)
        let retry = app.buttons["authentication-transaction-retry"]
        reveal(retry, in: app)
        XCTAssertTrue(app.staticTexts["authentication-connected"].exists)
        XCTAssertFalse(app.secureTextFields["wanikani-api-token-field"].exists)
        retry.tap()
        assertReplacementCommitted(in: app)
    }

    func testFailedReplacementSaveCanCancelAndKeepOriginalToken() {
        let app = launchAuthentication(extraArguments: ["-FixtureAuthenticationLoginFailureOnce", "credentialSave"])
        defer { app.terminate() }

        submit(replacementToken, in: app)
        confirmTokenReplacement(in: app)
        let cancel = app.buttons["authentication-transaction-cancel"]
        reveal(cancel, in: app)
        XCTAssertTrue(app.staticTexts["authentication-connected"].exists)
        XCTAssertFalse(app.secureTextFields["wanikani-api-token-field"].exists)
        cancel.tap()
        openAuthentication(in: app)
        XCTAssertFalse(app.buttons["authentication-transaction-retry"].exists)
        assertUnchangedToken(currentToken, in: app)
    }

    func testUnfinishedWorkBlocksReplacementButAllowsDeliberateSignOut() {
        let app = launchAuthentication(scenario: "interruptedSession")
        defer { app.terminate() }

        assertReplacementBlocked(in: app)
        let cancel = app.buttons["authentication-verification-cancel"]
        reveal(cancel, in: app)
        cancel.tap()
        assertConnectedWithEmptyDraft(in: app)

        let alert = requestSignOut(in: app)
        XCTAssertTrue(alert.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Saved Work"))
            .firstMatch.exists)
        alert.buttons["Cancel"].tap()
        XCTAssertTrue(alert.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["authentication-connected"].exists)
        assertReplacementBlocked(in: app)
        confirmSignOut(in: app)
    }

    func testUnchangedTokenPreservesPendingReviewAndStillBlocksReplacement() {
        // The seed has a completed meaning and a reading still to answer.
        let app = launchAuthentication(
            scenario: "pendingMutation", extraArguments: ["-UITestScenario", "reviewVocabulary"]
        )
        defer { app.terminate() }

        assertUnchangedToken(currentToken, in: app)
        assertReplacementBlocked(in: app)
    }

    private func launchAuthentication(
        scenario: String = "activeMidLevel", extraArguments: [String] = []
    ) -> XCUIApplication {
        let app = UITestApplicationFactory.make(initialSettings: true)
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated", "-FixtureAccountScenario", scenario,
            "-FixtureResetPersistentState"
        ] + extraArguments
        // Keep the factory's run ID for the wrapper's network violation check.
        app.launchEnvironment["IMIYOMI_EPHEMERAL_FIXTURE"] = "1"
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        XCTAssertEqual(app.launchEnvironment["WANIKANI_UI_TESTING"], "1")
        XCTAssertFalse(app.launchEnvironment["WANIKANI_UI_TEST_RUN_ID", default: ""].isEmpty)
        app.launch()
        openAuthentication(in: app)
        return app
    }

    private func openAuthentication(in app: XCUIApplication) {
        XCTAssertTrue(app.tabBars.buttons["Settings"].waitForExistence(timeout: 10))
        for name in ["settings-data-account", "Authentication"] {
            let link = app.buttons[name]
            reveal(link, in: app)
            link.tap()
        }
        XCTAssertTrue(app.staticTexts["authentication-connected"].waitForExistence(timeout: 5))
    }

    private func submit(_ token: String, in app: XCUIApplication) {
        reveal(app.secureTextFields["wanikani-api-token-field"], in: app)
        enterToken(token, in: app, usingGo: true)
    }

    private func assertConnectedWithEmptyDraft(in app: XCUIApplication) {
        let field = app.secureTextFields["wanikani-api-token-field"]
        let empty = NSPredicate(format: "enabled == YES AND (value == nil OR value == '' OR value == %@)",
                                field.placeholderValue ?? "API token")
        wait(for: [XCTNSPredicateExpectation(predicate: empty, object: field)], timeout: 5)
        XCTAssertTrue(app.staticTexts["authentication-connected"].exists)
        XCTAssertFalse(app.staticTexts["authentication-error"].exists)
        XCTAssertFalse(app.alerts["Replace this API token?"].exists)
    }

    private func assertUnchangedToken(_ token: String, in app: XCUIApplication) {
        submit(token, in: app)
        assertConnectedWithEmptyDraft(in: app)
    }

    private func assertReplacementCommitted(in app: XCUIApplication) {
        XCTAssertTrue(app.secureTextFields["wanikani-api-token-field"].waitForNonExistence(timeout: 10))
        openAuthentication(in: app)
        // A rebuilt root alone does not prove which credential survived.
        assertUnchangedToken(replacementToken, in: app)
    }

    private func assertReplacementBlocked(in app: XCUIApplication) {
        submit(replacementToken, in: app)
        let warning = app.staticTexts["authentication-error"]
        XCTAssertTrue(warning.waitForExistence(timeout: 5))
        XCTAssertTrue(warning.label.contains("Saved work needs attention"))
        XCTAssertFalse(app.alerts.buttons["Replace Token and Clear Data"].exists)
        XCTAssertTrue(app.staticTexts["authentication-connected"].exists)
    }

    private func requestSignOut(in app: XCUIApplication) -> XCUIElement {
        let button = app.buttons["authentication-sign-out"]
        reveal(button, in: app)
        button.tap()
        let alert = app.alerts["Sign Out of Imiyomi?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        return alert
    }

    private func confirmSignOut(in app: XCUIApplication) {
        requestSignOut(in: app).buttons["Sign Out and Clear Account Data"].tap()
        XCTAssertTrue(app.staticTexts["authentication-connected"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["authentication-sample"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.secureTextFields["wanikani-api-token-field"].exists)
        XCTAssertFalse(app.tabBars.firstMatch.exists)
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        XCTAssertTrue(element.waitForExistence(timeout: 5))
        for _ in 0..<8 {
            if element.isHittable { break }
            if !element.frame.isEmpty && element.frame.midY < app.frame.midY {
                app.swipeDown()
            } else {
                app.swipeUp()
            }
        }
        XCTAssertTrue(element.isHittable)
    }
}
