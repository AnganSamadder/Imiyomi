import XCTest

@MainActor
final class ProgressCoverageUITests: XCTestCase {
    private var application: XCUIApplication?

    override func setUpWithError() throws { continueAfterFailure = false }
    override func tearDownWithError() throws { application?.terminate() }

    func testPartialHistoryExplainsSourcesOnCardsAndRetainsUnknownAccuracy() {
        let app = launch(probe: "unknownCurrent")
        let coverage = element("progress-review-coverage-today", in: app)
        reveal(coverage, in: app)
        XCTAssertTrue(coverage.label.contains("this device"))
        XCTAssertTrue(coverage.label.contains("missing"))
        let completed = element("progress-reviews-completed-today", in: app)
        XCTAssertTrue(completed.label.contains("2"))
        let card = element("progress-review-comparison-today", in: app)
        let unknownAccuracy = card.staticTexts["—"].firstMatch
        reveal(unknownAccuracy, in: app)
        XCTAssertTrue(unknownAccuracy.exists,
                      "A missing question denominator must not become zero percent")

        let days = element("progress-days-coverage", in: app)
        reveal(days, in: app)
        XCTAssertTrue(days.label.contains("other devices"))
        let heatmap = element("progress-heatmap-coverage", in: app)
        reveal(heatmap, in: app)
        XCTAssertTrue(heatmap.label.contains("other devices"))
        let day = element("progress-heatmap-day-2025-01-15", in: app)
        reveal(day, in: app)
        day.tap()
        let selection = element("progress-heatmap-selection", in: app)
        XCTAssertTrue(selection.waitForExistence(timeout: 5))
        XCTAssertTrue(selection.label.contains("Reviews 2"))
        XCTAssertTrue(selection.label.contains("lesson starts 0"))
        XCTAssertTrue(app.buttons["progress-heatmap-unlock"].exists)
    }

    func testFailedRefreshMarksRetainedCardsAndRetryClearsStaleState_darkLargerText() {
        executionTimeAllowance = 240
        let app = launch(probe: "refreshReadFailsOnce", appearance: .dark, largerText: true)
        let completed = element("progress-reviews-completed-today", in: app)
        reveal(completed, in: app)
        XCTAssertTrue(completed.label.contains("2"))
        XCUIDevice.shared.press(.home)
        app.activate()
        let error = element("progress-refresh-error", in: app)
        reveal(error, in: app, scrollingUp: false)
        let accuracy = element("progress-accuracy-coverage", in: app)
        reveal(accuracy, in: app)
        XCTAssertTrue(accuracy.label.contains("Last loaded"))
        XCTAssertTrue(element("progress-accuracy-empty", in: app).exists)
        XCTAssertFalse(element("progress-accuracy-breakdown", in: app).exists)
        let coverage = element("progress-review-coverage-today", in: app)
        reveal(coverage, in: app)
        XCTAssertTrue(coverage.label.contains("Last loaded"))
        XCTAssertTrue(completed.label.contains("2"))
        let days = element("progress-days-coverage", in: app)
        reveal(days, in: app)
        XCTAssertTrue(days.label.contains("Last loaded"))

        // Retry is above the cards; move back through the same scroll view.
        let retry = app.buttons["progress-refresh-retry"]
        reveal(retry, in: app, scrollingUp: false)
        retry.tap()
        XCTAssertTrue(error.waitForNonExistence(timeout: 5))
        reveal(accuracy, in: app)
        XCTAssertFalse(accuracy.label.contains("Last loaded"))
        reveal(coverage, in: app)
        XCTAssertFalse(coverage.label.contains("Last loaded"))
        XCTAssertTrue(completed.label.contains("2"))
    }

    func testLevelBreakdownHasIndependentTypeDropdownsAndDetailNavigation() {
        verifyLevelBreakdown(appearance: .light, largerText: false)
    }

    func testLevelBreakdownHasIndependentTypeDropdowns_darkLargerText() {
        verifyLevelBreakdown(appearance: .dark, largerText: true)
    }

    private func verifyLevelBreakdown(appearance: UITestAppearance, largerText: Bool) {
        executionTimeAllowance = 240
        let app = launch(probe: nil, appearance: appearance, largerText: largerText)
        let level = app.buttons["progress-level-overview-1"]
        reveal(level, in: app)
        level.tap()
        let breakdown = element("progress-level-breakdown", in: app)
        reveal(breakdown, in: app)
        breakdown.tap()
        let radicals = element("progress-level-breakdown-radicals", in: app)
        let kanji = element("progress-level-breakdown-kanji", in: app)
        let vocabulary = element("progress-level-breakdown-vocabulary", in: app)
        reveal(vocabulary, in: app)
        XCTAssertLessThan(radicals.frame.minY, kanji.frame.minY)
        XCTAssertLessThan(kanji.frame.minY, vocabulary.frame.minY)
        XCTAssertFalse(app.buttons["progress-subject-302"].exists)
        kanji.tap()
        let burned = app.buttons["progress-subject-302"]
        reveal(burned, in: app)
        XCTAssertTrue(burned.label.contains("Burned"))
        let lowerMastery = app.buttons["progress-subject-303"]
        reveal(lowerMastery, in: app)
        XCTAssertFalse(lowerMastery.label.contains("Burned"), lowerMastery.label)
        XCTAssertLessThan(burned.frame.minY, lowerMastery.frame.minY)
        reveal(kanji, in: app, scrollingUp: false)
        kanji.tap()
        XCTAssertFalse(burned.exists)
        radicals.tap()
        XCTAssertFalse(burned.exists)
        // Keep Radicals closed while browsing Vocabulary, then navigate and return.
        radicals.tap()
        // Collapsing the grid moves Vocabulary above the previous scroll position.
        reveal(vocabulary, in: app, scrollingUp: false)
        vocabulary.tap()
        let room = app.buttons["progress-subject-301"]
        XCTAssertTrue(room.waitForExistence(timeout: 5))
        reveal(room, in: app)
        room.tap()
        XCTAssertTrue(element("subject-detail-identity", in: app).waitForExistence(timeout: 5))
        app.navigationBars.buttons["Back"].tap()
        XCTAssertTrue(room.waitForExistence(timeout: 5))
        XCTAssertFalse(burned.exists)
        reveal(vocabulary, in: app, scrollingUp: false)
        vocabulary.tap()
        XCTAssertFalse(room.exists)
    }

    func launch(
        probe: String?, appearance: UITestAppearance = .light, largerText: Bool = false,
        scenario: String = "activeMidLevel"
    ) -> XCUIApplication {
        let app = UITestApplicationFactory.make(appearance: appearance)
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario", scenario, "-FixtureResetPersistentState"
        ]
        if let probe {
            app.launchArguments += ["-FixtureProgressRetainedActivity", probe]
        } else if scenario == "activeMidLevel" {
            app.launchArguments += [
                "-FixtureScriptState", "read.subjectDetailAdjacent.initial.immediate.success.noPriorData"
            ]
        }
        if largerText {
            app.launchArguments += [
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"
            ]
        }
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        application = app
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Progress"].waitForExistence(timeout: 5))
        app.tabBars.buttons["Progress"].tap()
        XCTAssertTrue(element("progress-freshness", in: app).waitForExistence(timeout: 5))
        return app
    }

    func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    func reveal(_ element: XCUIElement, in app: XCUIApplication, scrollingUp: Bool = true) {
        for _ in 0..<20 {
            if element.exists && element.isHittable { return }
            let scrollView = app.scrollViews.firstMatch
            let start = scrollView.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: scrollingUp ? 0.8 : 0.2))
            let end = scrollView.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: scrollingUp ? 0.3 : 0.7))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        XCTAssertTrue(element.exists && element.isHittable)
    }
}
