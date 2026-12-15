import XCTest

@MainActor
final class PracticalOnboardingUITests: XCTestCase {
    private var application: XCUIApplication?

    override func setUpWithError() throws { continueAfterFailure = false }
    override func tearDownWithError() throws { application?.terminate() }

    func testPrivacyAndSampleLeaveWelcomeAvailableWithoutConnecting() throws {
        let app = launch(state: "onboarding")
        let privacy = app.buttons["onboarding-privacy"]
        XCTAssertTrue(privacy.waitForExistence(timeout: 5))
        reveal(privacy, in: app)
        privacy.tap()
        let welcome = app.navigationBars["Getting Started"]
        XCTAssertTrue(welcome.waitForNonExistence(timeout: 5))
        app.navigationBars.firstMatch.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(welcome.waitForExistence(timeout: 5))

        let sample = app.buttons["onboarding-sample"]
        reveal(sample, in: app)
        sample.tap()
        let sampleBar = app.navigationBars["Sample lesson"]
        XCTAssertTrue(sampleBar.waitForExistence(timeout: 5))
        XCTAssertFalse(app.secureTextFields["wanikani-api-token-field"].exists)
        let disclosure = "Practice one word without an account. Imiyomi won’t save or send your answers."
        XCTAssertTrue(app.staticTexts[disclosure].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["sample-done"].isHittable)
        let preview = XCTAttachment(screenshot: app.screenshot())
        preview.name = "Sample lesson before dismissal"
        preview.lifetime = .keepAlways
        add(preview)
        try app.performAccessibilityAudit(for: .contrast)

        // A swipe scoped to the short navigation bar may not cross the sheet's dismissal threshold.
        let start = sampleBar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)))
        XCTAssertTrue(sampleBar.waitForNonExistence(timeout: 5))
        XCTAssertTrue(welcome.waitForExistence(timeout: 5))
        XCTAssertTrue(sample.waitForExistence(timeout: 5))

        app.terminate()
        app.launchArguments.removeAll { $0 == "-FixtureResetPersistentState" }
        app.launch()
        XCTAssertTrue(app.buttons["onboarding-learn-study"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["onboarding-connect-account"].isEnabled)
    }

    func testGuideKeepsTokenGuidanceAfterCancellingHandoffAndFinishesAtSecureEntry() {
        let app = launch(state: "onboarding", extraArguments: ["-FixtureExternalHandoffDiscarded"])
        let learn = app.buttons["onboarding-learn-study"]
        XCTAssertTrue(learn.waitForExistence(timeout: 5))
        reveal(learn, in: app)
        learn.tap()
        let title = app.staticTexts["app-screen-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.label, "Study with Imiyomi")
        let primary = app.buttons["onboarding-primary-action"]
        for _ in 0..<2 {
            reveal(primary, in: app)
            primary.tap()
        }

        let effects = app.staticTexts["token-account-effects"]
        XCTAssertTrue(effects.waitForExistence(timeout: 5))
        XCTAssertEqual(title.label, "Connect Your Account")
        let warning = "When you submit lessons, reviews or edits, you change your WaniKani account."
        XCTAssertEqual(effects.label, warning)
        let handoff = app.buttons["external-handoff-apiTokens"]
        reveal(handoff, in: app)
        handoff.tap()
        let confirmation = app.alerts["Open Official WaniKani Site?"]
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        confirmation.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["onboarding-privacy"].exists)
        XCTAssertTrue(effects.exists)
        reveal(primary, in: app)
        primary.tap()
        XCTAssertTrue(app.secureTextFields["wanikani-api-token-field"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.progressIndicators["onboarding-progress"].exists)
        let permissions = app.buttons["authentication-token-permissions"]
        reveal(permissions, in: app)
        permissions.tap()
        // SwiftUI can give expanded guidance the disclosure's identifier.
        let accountWarning = app.staticTexts.matching(NSPredicate(format: "label == %@", warning)).firstMatch
        XCTAssertTrue(accountWarning.waitForExistence(timeout: 5))
        reveal(accountWarning, in: app)
        XCTAssertEqual(accountWarning.label, warning)
    }

    func testRejectedTokenLinkStaysBlockedAcrossRetries() {
        let app = launch(state: "signedOut", extraArguments: ["-FixtureExternalHandoffRejected"])
        let field = app.secureTextFields["wanikani-api-token-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        exerciseTokenHandoff(in: app, field: field, failureReason: "not an approved WaniKani address")
        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertFalse(app.tabBars.buttons["Today"].exists)
    }

    func testConnectReachesSecureEntryAndRetainsSkippedOutcomeAfterRelaunch() {
        let app = launch(state: "onboarding", extraArguments: ["-FixtureExternalHandoffDiscarded"])
        let connect = app.buttons["onboarding-connect-account"]
        XCTAssertTrue(connect.waitForExistence(timeout: 5))
        XCTAssertTrue(connect.isHittable, "Connect must be available on the opening screen")
        connect.tap()
        let field = app.secureTextFields["wanikani-api-token-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "One action must reach native token entry")
        XCTAssertFalse(app.progressIndicators["onboarding-progress"].exists)

        let submit = app.buttons["authentication-continue"]
        reveal(submit, in: app)
        submit.tap()
        let error = app.staticTexts["authentication-error"]
        XCTAssertTrue(error.waitForExistence(timeout: 5))
        XCTAssertEqual(error.label, "Enter your API token to continue.")
        reveal(field, in: app)
        field.tap()
        field.typeText("invalid-token")
        XCTAssertFalse((field.value as? String ?? "").contains("invalid-token"))
        UITestNativeControl.submitToken(field, in: app)
        wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate(
                format: "label == %@", "That token isn’t valid. Check it in WaniKani and try again."
            ),
            object: error
        )], timeout: 5)
        let cancel = app.buttons["authentication-verification-cancel"]
        reveal(cancel, in: app)
        cancel.tap()
        XCTAssertFalse(error.exists)
        XCTAssertTrue(field.isEnabled)

        // Only the guide outcome is durable; the credential draft is not.
        app.terminate()
        app.launchArguments.removeAll { $0 == "-FixtureResetPersistentState" }
        app.launch()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertFalse(app.progressIndicators["onboarding-progress"].exists)
        XCTAssertFalse(error.exists)
        exerciseTokenHandoff(in: app, field: field)
        XCTAssertFalse(app.tabBars.buttons["Today"].exists)
    }

    func testActiveVerificationCanBeCancelledAtTheSignedOutRoot() {
        let app = launch(state: "verifying")
        let field = app.secureTextFields["wanikani-api-token-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("fixture-sample")
        UITestNativeControl.submitToken(field, in: app)
        let submit = app.buttons["authentication-continue"]
        wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "enabled == false"), object: submit
        )], timeout: 5)
        let cancel = app.buttons["authentication-verification-cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        reveal(cancel, in: app)
        cancel.tap()
        XCTAssertTrue(field.isEnabled)
        XCTAssertTrue(submit.isEnabled)
        XCTAssertFalse(cancel.exists)
        XCTAssertFalse(app.staticTexts["authentication-error"].exists)
        XCTAssertFalse(app.tabBars.buttons["Today"].exists)
        field.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))
    }

    func testOptionalGuideRestoresItsStableStepAndSkipSurvivesRelaunch_darkLargerText() {
        let app = launch(state: "onboarding", extraArguments: [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"
        ], appearance: .dark)
        let learn = app.buttons["onboarding-learn-study"]
        XCTAssertTrue(learn.waitForExistence(timeout: 5))
        XCTAssertEqual(app.descendants(matching: .any)["onboarding-step-heading"].firstMatch.label, "Imiyomi")
        XCTAssertTrue(app.staticTexts["Unofficial WaniKani client"].exists)
        reveal(learn, in: app)
        learn.tap()
        let heading = app.descendants(matching: .any)["onboarding-step-heading"].firstMatch
        XCTAssertEqual(heading.label, "Build a Daily Learning Loop")
        let primary = app.buttons["onboarding-primary-action"]
        reveal(primary, in: app)
        primary.tap()
        XCTAssertEqual(heading.label, "Remember with Mnemonics and SRS")
        app.terminate()
        app.launchArguments.removeAll { $0 == "-FixtureResetPersistentState" }
        app.launch()
        XCTAssertTrue(heading.waitForExistence(timeout: 5))
        XCTAssertEqual(heading.label, "Remember with Mnemonics and SRS")
        let back = app.buttons["onboarding-back"]
        reveal(back, in: app)
        back.tap()
        XCTAssertEqual(heading.label, "Build a Daily Learning Loop")
        XCTAssertFalse(learn.exists)
        XCTAssertFalse(app.descendants(matching: .any)["onboarding-success-stories-toggle"].firstMatch.exists)
        let skip = app.buttons["onboarding-skip"]
        XCTAssertTrue(skip.isHittable)
        skip.tap()
        let field = app.secureTextFields["wanikani-api-token-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        app.terminate()
        app.launch()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertFalse(app.progressIndicators["onboarding-progress"].exists)
    }

    private func exerciseTokenHandoff(
        in app: XCUIApplication, field: XCUIElement,
        failureReason: String = "Your device could not open Manage API Tokens"
    ) {
        reveal(field, in: app)
        field.tap()
        field.typeText("invalid-token")
        XCTAssertFalse((field.value as? String ?? "").contains("invalid-token"))
        UITestNativeControl.submitToken(field, in: app)
        XCTAssertTrue(app.staticTexts["authentication-error"].waitForExistence(timeout: 5))
        let maskedDraft = field.value as? String
        let handoff = app.buttons["external-handoff-apiTokens"]
        reveal(handoff, in: app)
        handoff.tap()
        let confirmation = app.alerts["Open Official WaniKani Site?"]
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        confirmation.buttons["Cancel"].tap()
        XCTAssertTrue(field.exists)
        handoff.tap()
        confirmation.buttons["Continue in Browser"].tap()
        let failure = app.alerts["Couldn’t Open Manage API Tokens"]
        XCTAssertTrue(failure.waitForExistence(timeout: 5))
        let reason = failure.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", failureReason)).firstMatch
        XCTAssertTrue(reason.exists)
        for _ in 0..<2 {
            failure.buttons["external-handoff-apiTokens-retry"].firstMatch.tap()
            XCTAssertTrue(failure.waitForExistence(timeout: 5))
            XCTAssertTrue(reason.exists)
        }
        failure.buttons["external-handoff-apiTokens-cancel"].firstMatch.tap()
        XCTAssertTrue(field.exists)
        XCTAssertTrue(field.isEnabled)
        XCTAssertEqual(field.value as? String, maskedDraft)
        XCTAssertFalse(failure.exists)
    }

    private func launch(
        state: String, extraArguments: [String] = [], appearance: UITestAppearance = .light
    ) -> XCUIApplication {
        let app = UITestApplicationFactory.make(authenticationState: state, appearance: appearance)
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountScenario", "activeMidLevel",
            "-FixtureResetPersistentState"
        ] + extraArguments
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        application = app
        app.launch()
        return app
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<6 where !element.isHittable { app.scrollViews.firstMatch.swipeUp() }
        XCTAssertTrue(element.isHittable)
    }
}
