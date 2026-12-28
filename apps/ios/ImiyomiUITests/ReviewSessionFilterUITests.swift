import XCTest

@MainActor
final class ReviewSessionFilterUITests: XCTestCase {
    private func openFilters() -> XCUIApplication {
        continueAfterFailure = false
        let app = UITestApplicationFactory.make()
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated", "-FixtureAccountScenario", "activeMidLevel",
            "-FixtureResetPersistentState", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ]
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launch()

        let reviews = app.tabBars.buttons["Reviews"]
        XCTAssertTrue(reviews.waitForExistence(timeout: 10))
        reviews.tap()
        XCTAssertTrue(app.staticTexts["24 questions left"].waitForExistence(timeout: 10))
        let size = app.buttons["review-session-size"]
        XCTAssertTrue(size.waitForExistence(timeout: 5))
        size.tap()
        let disclosure = app.descendants(matching: .any).matching(identifier: "review-filter-disclosure").firstMatch
        XCTAssertTrue(disclosure.waitForExistence(timeout: 5))
        disclosure.tap()
        return app
    }

    func testClearingFiltersKeepsAManualLimitEqualToTheOldMatchCount() throws {
        let app = openFilters()
        defer { app.terminate() }
        select("Level 4", in: "review-filter-minimum", app: app)
        select("Level 4", in: "review-filter-maximum", app: app)
        XCTAssertTrue(app.buttons["review-size-4"].waitForExistence(timeout: 5))
        try app.performAccessibilityAudit(for: [.contrast, .textClipped])
        let custom = app.textFields["review-size-custom"]
        XCTAssertTrue(custom.waitForExistence(timeout: 5))
        custom.tap()
        custom.typeText("4")
        let apply = app.buttons["review-size-apply"]
        apply.tap()
        XCTAssertTrue(apply.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["写"].waitForExistence(timeout: 5))

        let size = app.buttons["review-session-size"]
        size.tap()
        let clear = app.buttons["review-filter-clear"]
        XCTAssertTrue(clear.waitForExistence(timeout: 5))
        clear.tap()
        XCTAssertTrue(app.buttons["review-size-12"].waitForExistence(timeout: 5))
        XCTAssertTrue(custom.waitForExistence(timeout: 5))
        XCTAssertEqual(custom.value as? String, "4")
        apply.tap()
        XCTAssertTrue(apply.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["部"].waitForExistence(timeout: 5))
        XCTAssertEqual(size.value as? String, "4 of 12 subjects")
    }

    func testRecoverFromNoMatchesAndFinishOneLevelFourKanji() {
        let app = openFilters()
        defer { app.terminate() }
        let reviews = app.tabBars.buttons["Reviews"]
        let size = app.buttons["review-session-size"]

        // This fixture has twelve due kanji and no radicals.
        select("Radicals", in: "review-filter-type", app: app)
        let apply = app.buttons["review-size-apply"]
        XCTAssertTrue(app.staticTexts["review-filter-empty"].waitForExistence(timeout: 5))
        XCTAssertFalse(apply.isEnabled)
        app.buttons["review-filter-clear"].tap()
        XCTAssertTrue(app.buttons["review-size-12"].waitForExistence(timeout: 5))
        select("Kanji", in: "review-filter-type", app: app)
        select("Level 4", in: "review-filter-minimum", app: app)
        select("Level 4", in: "review-filter-maximum", app: app)
        XCTAssertTrue(app.buttons["review-size-4"].waitForExistence(timeout: 5))
        let custom = app.textFields["review-size-custom"]
        XCTAssertTrue(custom.waitForExistence(timeout: 5))
        custom.tap()
        custom.typeText("1")
        apply.tap()
        XCTAssertTrue(apply.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["2 questions left"].waitForExistence(timeout: 5))
        XCTAssertEqual(size.value as? String, "1 of 12 subjects")

        // The first level-four kanji is 写. The original first prompt 部 stays due.
        for answer in ["Copy", "sha"] {
            let field = app.textFields["review-answer-field"]
            XCTAssertTrue(field.waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["写"].exists)
            field.tap()
            field.typeText(answer)
            let submit = app.buttons["review-submit-button"]
            UITestNativeControl.waitForSubmit(submit, above: app.keyboards.firstMatch)
            submit.tap()
            let result = app.descendants(matching: .any)["review-answer-result"].firstMatch
            XCTAssertTrue(result.waitForExistence(timeout: 5))
            XCTAssertEqual(result.label, "Correct")
            app.buttons["review-next-button"].tap()
        }
        let today = app.buttons["review-completion-today-button"]
        XCTAssertTrue(today.waitForExistence(timeout: 5))
        today.tap()
        XCTAssertTrue(app.staticTexts["app-screen-title"].waitForExistence(timeout: 5))
        reviews.tap()
        XCTAssertTrue(app.staticTexts["22 questions left"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["部"].exists)
        XCTAssertTrue(size.waitForExistence(timeout: 5))
        XCTAssertEqual(size.value as? String, "11 of 11 subjects")
    }

    private func select(_ option: String, in identifier: String, app: XCUIApplication) {
        let picker = app.buttons[identifier]
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        picker.tap()
        let choice = app.buttons[option]
        XCTAssertTrue(choice.waitForExistence(timeout: 5))
        choice.tap()
    }
}
