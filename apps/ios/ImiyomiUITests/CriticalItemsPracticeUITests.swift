import XCTest

@MainActor
final class CriticalItemsPracticeUITests: XCTestCase {
    func testRetryFinishAndReturnFromProgress() {
        continueAfterFailure = false
        let app = UITestApplicationFactory.make()
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launchEnvironment["IMIYOMI_EPHEMERAL_FIXTURE"] = "1"
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario", "criticalItems"
        ]
        app.launch()
        defer { app.terminate() }

        let tab = app.tabBars.buttons["Progress"]
        XCTAssertTrue(tab.waitForExistence(timeout: 8))
        tab.tap()
        let entry = app.buttons.matching(NSPredicate(format: "label == %@", "Practice Critical Items")).firstMatch
        let scroll = app.scrollViews.firstMatch
        XCTAssertTrue(scroll.waitForExistence(timeout: 5))
        for _ in 0..<20 where !entry.isHittable {
            let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
            let end = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        XCTAssertTrue(entry.isHittable)
        entry.tap()
        let start = app.buttons["critical-practice-start"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        XCTAssertEqual(start.label, "Start 2 Questions")
        start.tap()
        let field = app.textFields["critical-practice-answer"]
        let next = app.buttons["critical-practice-next"]
        func answer(_ answer: String, expecting action: String) {
            XCTAssertTrue(field.wait(for: \.isHittable, toEqual: true, timeout: 5))
            field.tap()
            field.typeText(answer + "\n")
            XCTAssertTrue(next.wait(for: \.isHittable, toEqual: true, timeout: 5))
            XCTAssertEqual(next.label, action)
            next.tap()
        }
        XCTAssertTrue(app.staticTexts["Vocabulary Meaning"].waitForExistence(timeout: 5))
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertEqual(field.label, "Vocabulary Meaning for 部屋")
        answer("house", expecting: "Try Again")
        answer("room", expecting: "Continue")
        XCTAssertTrue(app.staticTexts["Vocabulary Reading"].waitForExistence(timeout: 5))
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertEqual(field.label, "Vocabulary Reading for 部屋")
        answer("heya", expecting: "Finish")
        let done = app.buttons["critical-practice-done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        done.tap()
        XCTAssertTrue(entry.wait(for: \.isHittable, toEqual: true, timeout: 5))
        entry.tap()
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        XCTAssertEqual(start.label, "Start 2 Questions")
        app.navigationBars.buttons["Done"].tap()
    }
}
