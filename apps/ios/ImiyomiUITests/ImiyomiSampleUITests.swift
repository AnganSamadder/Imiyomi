import XCTest

@MainActor
final class ImiyomiSampleUITests: XCTestCase {
    private var application: XCUIApplication?

    override func setUpWithError() throws { continueAfterFailure = false }
    override func tearDownWithError() throws { application?.terminate() }

    func testWelcomeSampleRetriesBothQuestionsAndResetsWithoutSkippingWelcome() {
        let app = launch(state: "onboarding")
        startReview(in: app)
        let check = app.buttons["sample-check"]
        XCTAssertFalse(check.isEnabled)
        let meaning = app.textFields["sample-meaning"]
        tap(meaning, in: app)
        meaning.typeText("river")
        tap(check, in: app)
        let retry = app.staticTexts["sample-retry"]
        XCTAssertTrue(retry.waitForExistence(timeout: 5))
        XCTAssertFalse(check.isEnabled)
        XCTAssertFalse(app.textFields["sample-reading"].exists)

        submit("Mountain", to: "sample-meaning", in: app)
        XCTAssertTrue(app.textFields["sample-reading"].waitForExistence(timeout: 5))
        XCTAssertFalse(retry.exists)
        XCTAssertFalse(check.isEnabled)
        submit("kawa", to: "sample-reading", in: app)
        XCTAssertTrue(retry.waitForExistence(timeout: 5))
        submit("yama", to: "sample-reading", in: app)
        let completion = app.descendants(matching: .any)["sample-complete"].firstMatch
        XCTAssertTrue(completion.waitForExistence(timeout: 5))
        tap(app.buttons["sample-reset"], in: app)
        XCTAssertTrue(app.buttons["sample-show-reading"].waitForExistence(timeout: 5))
        XCTAssertFalse(completion.exists)
        tap(app.buttons["sample-done"], in: app)
        XCTAssertTrue(app.buttons["onboarding-connect-account"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.secureTextFields["wanikani-api-token-field"].exists)
    }

    func testAccountSampleDiscardsUnfinishedReviewOnDismissalAtLargerText() {
        let app = launch(state: "signedOut", appearance: .dark, extraArguments: [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"
        ])
        let tokenField = app.secureTextFields["wanikani-api-token-field"]
        XCTAssertTrue(tokenField.waitForExistence(timeout: 5))
        startReview(in: app)
        let meaning = app.textFields["sample-meaning"]
        tap(meaning, in: app)
        meaning.typeText("moun")
        tap(app.buttons["sample-done"], in: app)
        XCTAssertTrue(tokenField.waitForExistence(timeout: 5))
        startReview(in: app)
        XCTAssertFalse(app.buttons["sample-check"].isEnabled)
        tap(app.buttons["sample-reset"], in: app)
        XCTAssertTrue(app.buttons["sample-show-reading"].waitForExistence(timeout: 5))
        tap(app.buttons["sample-done"], in: app)
        XCTAssertTrue(tokenField.waitForExistence(timeout: 5))
        XCTAssertFalse(app.tabBars.buttons["Today"].exists)
    }

    private func launch(
        state: String, appearance: UITestAppearance = .light, extraArguments: [String] = []
    ) -> XCUIApplication {
        let app = UITestApplicationFactory.make(authenticationState: state, appearance: appearance)
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountScenario", "activeMidLevel", "-FixtureResetPersistentState"
        ] + extraArguments
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        application = app
        app.launch()
        return app
    }

    private func startReview(in app: XCUIApplication) {
        tap(app.buttons["Try a sample"], in: app)
        tap(app.buttons["sample-show-reading"], in: app)
        tap(app.buttons["sample-start-review"], in: app)
        XCTAssertTrue(app.textFields["sample-meaning"].waitForExistence(timeout: 5))
    }

    private func submit(_ answer: String, to identifier: String, in app: XCUIApplication) {
        let field = app.textFields[identifier]
        tap(field, in: app)
        field.typeText(answer + "\n")
    }

    private func tap(_ element: XCUIElement, in app: XCUIApplication) {
        XCTAssertTrue(element.waitForExistence(timeout: 5))
        for _ in 0..<6 where !element.isHittable { app.scrollViews.firstMatch.swipeUp() }
        XCTAssertTrue(element.isHittable)
        element.tap()
    }
}
