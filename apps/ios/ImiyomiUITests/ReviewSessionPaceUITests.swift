import XCTest

@MainActor
final class ReviewSessionPaceUITests: XCTestCase {
    func testFiveMinuteEstimateCanBeAppliedAndOverridden() {
        continueAfterFailure = false
        let app = UITestApplicationFactory.make(appearance: .dark)
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated", "-FixtureAccountScenario", "activeMidLevel",
            "-FixtureResetPersistentState", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ]
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launch()
        defer { app.terminate() }

        let reviews = app.tabBars.buttons["Reviews"]
        XCTAssertTrue(reviews.waitForExistence(timeout: 10))
        reviews.tap()
        XCTAssertTrue(app.staticTexts["24 questions left"].waitForExistence(timeout: 10))
        let size = app.buttons["review-session-size"]
        XCTAssertTrue(size.waitForExistence(timeout: 5))
        size.tap()
        let estimate = app.buttons["review-size-five-minutes"]
        XCTAssertTrue(estimate.waitForExistence(timeout: 5))
        XCTAssertEqual(estimate.label, "I have five minutes")
        XCTAssertEqual(estimate.value as? String,
                       "8 subjects. We estimate 15 seconds per question and leave a minute for retries. No timer or cutoff.")
        XCTAssertFalse(estimate.isSelected)
        estimate.tap()
        XCTAssertTrue(estimate.isSelected)
        let apply = app.buttons["review-size-apply"]
        apply.tap()
        XCTAssertTrue(apply.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["16 questions left"].waitForExistence(timeout: 5))
        XCTAssertEqual(size.value as? String, "8 of 12 subjects")
        XCTAssertEqual(app.buttons["review-wrap-up-button"].value as? String, "Off")

        size.tap()
        let ten = app.buttons["review-size-10"]
        XCTAssertTrue(ten.waitForExistence(timeout: 5))
        XCTAssertTrue(estimate.isSelected)
        ten.tap()
        XCTAssertFalse(estimate.isSelected)
        apply.tap()
        XCTAssertTrue(apply.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["20 questions left"].waitForExistence(timeout: 5))
        XCTAssertEqual(size.value as? String, "10 of 12 subjects")
    }
}
