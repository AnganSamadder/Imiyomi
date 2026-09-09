import XCTest

@MainActor
final class KanaChartUITests: FixtureUITestCase {
    func testAllGroupsBackspaceAndReopeningPreserveAnswer() {
        let app = launchFixture("signedOut")
        let open = app.buttons["kana-chart-open-button"]
        XCTAssertTrue(open.waitForExistence(timeout: 5))
        open.tap()

        let backspace = app.buttons["review-kana-backspace-button"]
        XCTAssertTrue(backspace.waitForExistence(timeout: 5))
        XCTAssertFalse(backspace.isEnabled)

        for kana in ["あ", "が", "きゃ", "っ"] {
            let button = app.buttons["review-kana-\(kana)"]
            for _ in 0..<20 {
                if button.exists && button.isHittable { break }
                app.scrollViews.firstMatch.swipeUp()
            }
            XCTAssertTrue(button.isHittable, kana)
            button.tap()
        }

        let done = app.buttons["review-kana-done-button"]
        done.tap()
        XCTAssertTrue(open.waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["kana-chart-answer"].label, "あがきゃっ")
        XCTAssertFalse(done.exists)
        open.tap()

        let answer = app.staticTexts["review-kana-current-answer"]
        XCTAssertTrue(answer.waitForExistence(timeout: 5))
        XCTAssertEqual(answer.label, "あがきゃっ")
        for expected in ["あがきゃ", "あがき", "あが", "あ", "Tap kana below"] {
            XCTAssertTrue(backspace.isEnabled)
            backspace.tap()
            XCTAssertEqual(answer.label, expected)
        }
        XCTAssertFalse(backspace.isEnabled)
        done.tap()
        XCTAssertTrue(open.waitForExistence(timeout: 5))
        open.tap()
        XCTAssertTrue(answer.waitForExistence(timeout: 5))
        XCTAssertEqual(answer.label, "Tap kana below")
        XCTAssertFalse(backspace.isEnabled)
    }
}
