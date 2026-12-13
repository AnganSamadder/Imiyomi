import XCTest

@MainActor
final class SubjectSearchUITests: FixtureUITestCase {
    func testExplicitButtonAndKeyboardSubmitWithStaticReadableResults() {
        let app = launchFixture("searchResults")
        openSearch(app)
        replaceQuery("room", app)
        XCTAssertEqual(requestCount(app), "Search requests: 0")
        reveal(app.buttons["subject-search-submit"], app)
        app.buttons["subject-search-submit"].tap()
        assertSummary("3 results found for room", app)
        let radical = app.descendants(matching: .any)["subject-search-result-1"].firstMatch
        reveal(radical, app)
        XCTAssertTrue(radical.label.contains("room-1"))
        XCTAssertTrue(radical.label.contains("Room"))
        XCTAssertFalse(app.buttons["subject-search-result-1"].exists)
        returnToTop(app)
        replaceQuery("へや", app, submitWithKeyboard: true)
        assertSummary("2 results found for へや", app)
        XCTAssertEqual(requestCount(app), "Search requests: 2")
    }

    func testDraftOwnerBlankResetShortLatinAndJapaneseSubmission() {
        let app = launchFixture("searchResults")
        openSearch(app)
        submit("room", app)
        assertSummary("3 results found for room", app)
        returnToTop(app)
        replaceQuery("another", app)
        XCTAssertEqual(app.staticTexts["subject-search-summary"].label, "3 results found for room")
        replaceQuery("", app)
        XCTAssertTrue(app.staticTexts["subject-search-guidance"].exists)
        XCTAssertFalse(app.staticTexts["subject-search-summary"].exists)
        replaceQuery("é", app, submitWithKeyboard: true)
        XCTAssertTrue(app.staticTexts["subject-search-short-query-guidance"].waitForExistence(timeout: 5))
        XCTAssertEqual(requestCount(app), "Search requests: 1")
        replaceQuery("部", app, submitWithKeyboard: true)
        assertSummary("2 results found for 部", app)
    }

    func testFailureRetainsDraftAndRetryIsExplicit() {
        let app = launchFixture("searchFailure")
        openSearch(app)
        submit("room", app)
        reveal(app.buttons["subject-search-retry"], app)
        XCTAssertTrue(app.staticTexts["subject-search-failure"].label.contains("Reconnect"))
        app.buttons["subject-search-retry"].tap()
        assertSummary("3 results found for room", app)
        XCTAssertEqual(requestCount(app), "Search requests: 2")
    }

    func testCooldownBlankEditAndNavigationKeepDeadlineWithoutResubmission() {
        let app = launchFixture("searchCooldown")
        openSearch(app)
        submit("room", app)
        let deadline = app.staticTexts["subject-search-retry-deadline"]
        reveal(deadline, app)
        let original = deadline.label
        returnToTop(app)
        replaceQuery("", app)
        app.buttons["subject-search-account"].tap()
        app.navigationBars["Account"].buttons.element(boundBy: 0).tap()
        reveal(deadline, app)
        XCTAssertEqual(deadline.label, original)
        XCTAssertFalse(app.buttons["subject-search-retry"].isEnabled)
        XCTAssertEqual(requestCount(app), "Search requests: 1")
        reveal(app.buttons["fixture-search-advance-time"], app)
        app.buttons["fixture-search-advance-time"].tap()
        XCTAssertFalse(deadline.exists)
        XCTAssertEqual(requestCount(app), "Search requests: 1")
        returnToTop(app)
        submit("room", app)
        assertSummary("3 results found for room", app)
    }

    func testHeldSearchSurvivesBackAccountAndBackgroundWithoutResubmission() {
        let app = launchFixture("searchSuspended")
        openSearch(app)
        submit("room", app)
        XCTAssertEqual(requestCount(app), "Search requests: 1")
        backToKana(app)
        assertFixtureIsolation(app)
        openSearch(app)
        app.buttons["subject-search-account"].tap()
        app.navigationBars["Account"].buttons.element(boundBy: 0).tap()
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertEqual(requestCount(app), "Search requests: 1")
        completeCurrent(app)
        assertSummary("3 results found for room", app)
    }

    func testLateSupersededResultCannotReplaceNewSubmission() {
        let app = launchFixture("searchSuspended")
        openSearch(app)
        submit("room", app)
        submit("へや", app)
        XCTAssertEqual(requestCount(app), "Search requests: 2")
        completeCurrent(app)
        assertSummary("2 results found for へや", app)
        releaseOlder(app)
        assertSummary("2 results found for へや", app)
    }

    func testReplacementClearsHeldSearchAndReentryNeedsExplicitSubmit() {
        let app = launchFixture("searchSuspended")
        openSearch(app)
        submit("room", app)
        app.buttons["subject-search-account"].tap()
        enterToken("fixture-replacement-token", in: app)
        confirmTokenReplacement(in: app)
        waitForEnabled(app.buttons["authentication-continue"])
        app.navigationBars["Account"].buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.staticTexts["subject-search-guidance"].exists)
        XCTAssertEqual(requestCount(app), "Search requests: 1")
        releaseOlder(app)
        XCTAssertFalse(app.staticTexts["subject-search-summary"].exists)
        returnToTop(app)
        submit("replacement", app)
        completeCurrent(app)
        assertSummary("3 results found for replacement", app)
    }

    func testFailedSaveAndDeleteClearHeldSearchBeforeRetainedAccountRebind() {
        for scenario in ["searchSaveFailure", "searchDeleteFailure"] {
            let app = launchFixture(scenario)
            openSearch(app)
            submit("room", app)
            app.buttons["subject-search-account"].tap()
            if scenario == "searchSaveFailure" {
                enterToken("fixture-replacement-token", in: app)
                confirmTokenReplacement(in: app)
            } else {
                app.buttons["authentication-sign-out"].tap()
                app.buttons["Sign Out and Clear Account Data"].tap()
            }
            XCTAssertTrue(app.staticTexts["authentication-transaction-error"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["authentication-connected"].exists)
            app.navigationBars["Account"].buttons.element(boundBy: 0).tap()
            XCTAssertTrue(app.staticTexts["subject-search-guidance"].exists)
            XCTAssertEqual(requestCount(app), "Search requests: 1")
            releaseOlder(app)
            XCTAssertFalse(app.staticTexts["subject-search-summary"].exists)
            returnToTop(app)
            submit("room", app)
            completeCurrent(app)
            assertSummary("3 results found for room", app)
            finishFixture()
        }
    }

    func testSignOutRemovesSearchRouteWithoutRemovingKana() {
        let app = launchFixture("searchResults")
        openSearch(app)
        submit("room", app)
        app.buttons["subject-search-account"].tap()
        app.buttons["authentication-sign-out"].tap()
        app.buttons["Sign Out and Clear Account Data"].tap()
        backToKana(app)
        XCTAssertFalse(app.buttons["subject-search-open"].exists)
        XCTAssertTrue(app.buttons["kana-chart-open-button"].exists)
    }

    func testLargeFiniteCorpusReportsFullCountAndVisibleLimit() {
        let app = launchFixture("searchLarge")
        openSearch(app)
        submit("room", app)
        let summary = app.staticTexts["subject-search-summary"]
        reveal(summary, app)
        XCTAssertTrue(["10000 results found for room", "10,000 results found for room"].contains(summary.label))
        let limit = app.staticTexts["subject-search-limit-summary"]
        reveal(limit, app)
        XCTAssertEqual(limit.label, "Showing the first 500 results.")
        XCTAssertTrue(app.buttons["subject-search-account"].isHittable)
    }

    private func openSearch(_ app: XCUIApplication) {
        app.buttons["subject-search-open"].tap()
        XCTAssertTrue(app.navigationBars["Search"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.textFields["subject-search-field"].waitForExistence(timeout: 5))
    }
    private func submit(_ query: String, _ app: XCUIApplication) {
        replaceQuery(query, app)
        app.buttons["subject-search-submit"].tap()
    }
    private func replaceQuery(_ query: String, _ app: XCUIApplication, submitWithKeyboard: Bool = false) {
        let field = app.textFields["subject-search-field"]
        reveal(field, app)
        field.tap()
        if let old = field.value as? String, old != field.placeholderValue {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count))
        }
        if !query.isEmpty { field.typeText(query) }
        if submitWithKeyboard { app.keyboards.buttons["Search"].tap() }
    }
    private func assertSummary(_ value: String, _ app: XCUIApplication) {
        let summary = app.staticTexts["subject-search-summary"]
        reveal(summary, app)
        XCTAssertEqual(summary.label, value)
    }
    private func requestCount(_ app: XCUIApplication) -> String {
        let count = app.staticTexts["fixture-search-requests"]
        reveal(count, app)
        return count.label
    }
    private func completeCurrent(_ app: XCUIApplication) {
        let button = app.buttons["fixture-search-complete"]
        reveal(button, app)
        waitForEnabled(button)
        button.tap()
    }
    private func releaseOlder(_ app: XCUIApplication) {
        let button = app.buttons["fixture-search-release-old"]
        reveal(button, app)
        waitForEnabled(button)
        button.tap()
    }
    private func reveal(_ element: XCUIElement, _ app: XCUIApplication) {
        if element.isHittable { return }
        returnToTop(app)
        for _ in 0..<6 {
            if element.isHittable { return }
            app.swipeUp()
        }
        XCTAssertTrue(element.isHittable)
    }
    private func returnToTop(_ app: XCUIApplication) {
        for _ in 0..<6 {
            if app.textFields["subject-search-field"].isHittable { return }
            app.swipeDown()
        }
    }
}
