import XCTest

@MainActor
final class SearchRefinementUITests: XCTestCase {
    private var application: XCUIApplication?

    override func setUpWithError() throws {
        continueAfterFailure = false
        executionTimeAllowance = 180
    }

    override func tearDownWithError() throws { application?.terminate() }

    func testSubmittedFiltersSurviveRelaunchAndDraftChangesRequireSearch() {
        let app = UITestApplicationFactory.make(appearance: .light)
        app.launchArguments += ["-FixtureAccount", "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario", "activeMidLevel", "-FixtureResetPersistentState"]
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        application = app
        app.launch()
        app.launchArguments.removeAll { $0 == "-FixtureResetPersistentState" }
        openSearch(in: app)
        select("subject-search-type-filter", option: "Vocabulary", in: app)
        select("subject-search-level-filter", option: "Level 1", in: app)
        let field = app.textFields["subject-search-field"]
        reveal(field, in: app)
        field.tap()
        field.typeText("room")
        XCTAssertFalse(app.staticTexts["subject-search-summary"].exists)
        app.keyboards.buttons["Search"].tap()
        let summary = app.staticTexts["subject-search-summary"]
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        XCTAssertEqual(summary.label, "1 result found for room")
        let owner = app.staticTexts["subject-search-submitted-filters"]
        XCTAssertTrue(owner.label.contains("Vocabulary · Level 1"))
        app.terminate()
        app.launch()
        openSearch(in: app)
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        XCTAssertEqual(summary.label, "1 result found for room")
        XCTAssertTrue(owner.label.contains("Vocabulary · Level 1"))
        select("subject-search-level-filter", option: "Level 2", in: app)
        XCTAssertEqual(summary.label, "1 result found for room")
        XCTAssertTrue(owner.label.contains("Vocabulary · Level 1"))
        let submit = app.buttons["subject-search-submit"]
        reveal(submit, in: app)
        submit.tap()
        XCTAssertTrue(app.staticTexts["Nothing was found for room"].waitForExistence(timeout: 5))
        XCTAssertTrue(owner.label.contains("Vocabulary · Level 2"))
    }

    func testPageSixDefinitionBackAndRelaunchStartsFirstWindow() {
        let app = UITestApplicationFactory.make(appearance: .light)
        app.launchArguments += ["-FixtureAccount", "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario", "highWorkload", "-FixtureResetPersistentState"]
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        application = app
        app.launch()
        app.launchArguments.removeAll { $0 == "-FixtureResetPersistentState" }
        openSearch(in: app)
        let field = app.textFields["subject-search-field"]
        reveal(field, in: app)
        field.tap()
        field.typeText("Fixture")
        app.keyboards.buttons["Search"].tap()
        let range = app.staticTexts["subject-search-limit-summary"]
        XCTAssertTrue(range.waitForExistence(timeout: 5))
        XCTAssertEqual(range.label, "Showing 1–100 of 620 results.")
        let next = app.buttons["subject-search-page-next"]
        for page in 1...5 {
            reveal(next, in: app)
            XCTAssertTrue(next.isEnabled)
            next.tap()
            let expected = "Showing \(page * 100 + 1)–\((page + 1) * 100) of 620 results."
            let matches = NSPredicate(format: "label == %@", expected)
            expectation(for: matches, evaluatedWith: range)
            waitForExpectations(timeout: 5)
        }
        let result = app.buttons["subject-search-result-9180"]
        reveal(result, in: app)
        result.tap()
        XCTAssertTrue(app.staticTexts["Fixture 9180"].firstMatch.waitForExistence(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        reveal(range, in: app)
        XCTAssertEqual(range.label, "Showing 501–600 of 620 results.")
        let previous = app.buttons["subject-search-page-previous"]
        reveal(previous, in: app)
        previous.tap()
        XCTAssertEqual(range.label, "Showing 401–500 of 620 results.")
        app.terminate()
        app.launch()
        openSearch(in: app)
        XCTAssertTrue(range.waitForExistence(timeout: 5))
        XCTAssertEqual(range.label, "Showing 1–100 of 620 results.")
    }

    private func openSearch(in app: XCUIApplication) {
        if app.textFields["subject-search-field"].waitForExistence(timeout: 2) { return }
        app.tabBars.buttons["Today"].tap()
        let tool = app.buttons["today-tool-search"]
        reveal(tool, in: app)
        tool.tap()
        XCTAssertTrue(app.textFields["subject-search-field"].waitForExistence(timeout: 5))
    }

    private func select(_ identifier: String, option: String, in app: XCUIApplication) {
        let picker = app.buttons[identifier]
        reveal(picker, in: app)
        picker.tap()
        let choice = app.buttons[option]
        XCTAssertTrue(choice.waitForExistence(timeout: 5))
        choice.tap()
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        XCTAssertTrue(element.waitForExistence(timeout: 5))
        for _ in 0..<12 where !element.isHittable {
            if element.frame.midY < app.frame.midY { app.swipeDown() } else { app.swipeUp() }
        }
        XCTAssertTrue(element.isHittable)
    }
}
