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
        reveal(coverage, in: app)
        XCTAssertFalse(coverage.label.contains("Last loaded"))
        XCTAssertTrue(completed.label.contains("2"))
    }

    private func launch(
        probe: String, appearance: UITestAppearance = .light, largerText: Bool = false
    ) -> XCUIApplication {
        let app = UITestApplicationFactory.make(appearance: appearance)
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario", "activeMidLevel", "-FixtureResetPersistentState",
            "-FixtureProgressRetainedActivity", probe
        ]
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

    private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication, scrollingUp: Bool = true) {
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
