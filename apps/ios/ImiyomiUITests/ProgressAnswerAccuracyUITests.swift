import XCTest

extension ProgressCoverageUITests {
    func testAnswerAccuracyExpandsIndependentlyOfReviewPeriods() {
        verifyAnswerAccuracy(appearance: .light, largerText: false)
    }

    func testAnswerAccuracyExpandsIndependentlyOfReviewPeriods_darkLargerText() {
        verifyAnswerAccuracy(appearance: .dark, largerText: true)
    }

    private func verifyAnswerAccuracy(appearance: UITestAppearance, largerText: Bool) {
        executionTimeAllowance = 240
        // The ordinary Room account has statistics but no dated review events.
        let app = launch(probe: nil, appearance: appearance, largerText: largerText, scenario: "criticalItems")
        let breakdown = element("progress-accuracy-breakdown", in: app)
        let meaning = element("progress-accuracy-vocabulary-meaning", in: app)
        let reading = element("progress-accuracy-vocabulary-reading", in: app)
        let overall = element("progress-accuracy-overall-meaning", in: app)
        reveal(overall, in: app)
        XCTAssertTrue(overall.label.contains("21 of 50 correct"), overall.label)
        reveal(breakdown, in: app)
        XCTAssertFalse(meaning.exists)
        breakdown.tap()

        for row in [meaning, reading] {
            reveal(row, in: app)
            XCTAssertTrue(row.label.contains("Vocabulary"), row.label)
            XCTAssertTrue(row.label.contains("21 of 50 correct"), row.label)
            XCTAssertTrue(row.label.contains("42 percent"), row.label)
            XCTAssertFalse(row.label.contains("lowest accuracy"), row.label)
        }
        reveal(breakdown, in: app, scrollingUp: false)
        breakdown.tap()
        XCTAssertTrue(meaning.waitForNonExistence(timeout: 5))
        XCTAssertFalse(reading.exists)

        let today = element("progress-reviews-completed-today", in: app)
        reveal(today, in: app)
        XCTAssertEqual(today.label.filter(\.isNumber), "0", today.label)
    }
}
