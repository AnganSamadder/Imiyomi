import XCTest

@MainActor
final class LessonOwnerUITests: FixtureUITestCase {
    func testReadyAccountOpensOriginalStudyView() {
        let app = openLessons("lessonsReady")
        XCTAssertTrue(app.otherElements["lesson-subject-identity"].waitForExistence(timeout: 5)
            || app.staticTexts["lesson-subject-identity"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["authentication-cached-continue"].exists)
        assertFixtureIsolation(app)
    }

    func testSuccessfulEmptyQueueReturnsToExistingTodayRoute() {
        let app = openLessons("lessonsEmpty")
        let returnButton = app.buttons["lesson-empty-return-to-today"]
        XCTAssertTrue(returnButton.waitForExistence(timeout: 5))
        returnButton.tap()
        XCTAssertTrue(app.navigationBars["Today"].waitForExistence(timeout: 5))
    }

    func testOfflineAccountUsesOriginalReadOnlyCachedFlow() {
        let app = openLessons("lessonsOfflineCache")
        let button = app.buttons["authentication-cached-continue"]
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        scrollTo(button, app)
        XCTAssertTrue(button.isEnabled)
        button.tap()
        XCTAssertTrue(app.otherElements["cached-read-only-root"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["lesson-picker-button"].exists)
        assertFixtureIsolation(app)
    }

    func testWrongAccountCannotContinueWithCachedData() {
        let app = openLessons("lessonsWrongAccount")
        let button = app.buttons["authentication-cached-continue"]
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        scrollTo(button, app)
        XCTAssertFalse(button.isEnabled)
        XCTAssertFalse(app.buttons["lesson-picker-button"].exists)
        assertFixtureIsolation(app)
    }

    private func openLessons(_ scenario: String) -> XCUIApplication {
        let app = launchFixture(scenario)
        app.buttons["lessons-open-button"].tap()
        return app
    }

    private func scrollTo(_ element: XCUIElement, _ app: XCUIApplication) {
        for _ in 0..<4 where !element.isHittable { app.swipeUp() }
        XCTAssertTrue(element.isHittable)
    }
}
