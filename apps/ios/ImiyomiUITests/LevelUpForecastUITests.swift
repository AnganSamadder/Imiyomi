import XCTest

@MainActor
final class LevelUpForecastUITests: XCTestCase {
    func testCurrentForecastExplainsTheEstimateAndFollowsLevelSelection() {
        let app = launch("activeMidLevel", completeLevel: true)
        defer { app.terminate() }

        let todayTarget = reveal("dashboard-level-up-progress", in: app)
        XCTAssertEqual(todayTarget.label, "16 of 17 kanji needed for level up")
        openProgress(in: app)
        let target = reveal("progress-forecast-target", in: app)
        XCTAssertTrue(target.label.contains("1 more kanji"))
        let estimate = reveal("progress-forecast-estimate", in: app)
        // One Level 1 Apprentice I review is due at 16:00 UTC. 4 + 8 + 23 hours remain.
        let expected = Date(timeIntervalSince1970: 1_736_956_800 + 35 * 3_600)
        XCTAssertTrue(estimate.label.contains(expected.formatted(date: .abbreviated, time: .shortened)), estimate.label)
        reveal("progress-forecast-details", in: app).tap()
        XCTAssertTrue(reveal("progress-forecast-reviews", in: app).label.contains("二"))
        let assumptions = reveal("progress-forecast-assumptions", in: app)
        XCTAssertTrue(assumptions.label.contains("correctly"))

        reveal("progress-level-overview-2", in: app, towardTop: true).tap()
        XCTAssertTrue(app.descendants(matching: .any)["progress-level-locked-banner"].waitForExistence(timeout: 5))
        XCTAssertFalse(estimate.exists)
        reveal("progress-level-overview-1", in: app, towardTop: true).tap()
        XCTAssertTrue(estimate.waitForExistence(timeout: 5))
    }

    func testMixedQueueDoesNotClaimAWholeLevelFromOneKanji() {
        let app = launch("reviewPreviewMixed")
        defer { app.terminate() }
        _ = reveal("dashboard-level-kanji", in: app)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label == %@", "0 of 1 passed")).firstMatch.exists)
        XCTAssertFalse(app.descendants(matching: .any)["dashboard-level-up-progress"].exists)
        openProgress(in: app)
        _ = reveal("progress-forecast-catalog", in: app)
        XCTAssertFalse(app.descendants(matching: .any)["progress-forecast-target"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["progress-forecast-estimate"].exists)
        reveal("progress-forecast-details", in: app).tap()
        XCTAssertTrue(reveal("progress-forecast-reviews", in: app).label.contains("部"))
    }

    func testUnverifiedForecastStillAllowsCriticalPracticeAndReturn() {
        let app = launch("criticalItems")
        defer { app.terminate() }
        openProgress(in: app)
        _ = reveal("progress-forecast-catalog", in: app)
        reveal("progress-forecast-details", in: app).tap()
        XCTAssertTrue(reveal("progress-forecast-unknown", in: app).label.contains("写"))

        let entry = app.buttons.matching(NSPredicate(format: "label == %@", "Practice Critical Items")).firstMatch
        reveal(entry, in: app).tap()
        let start = app.buttons["critical-practice-start"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        XCTAssertEqual(start.label, "Start 2 Questions")
        app.navigationBars.buttons["Done"].tap()
        XCTAssertTrue(entry.wait(for: \.isHittable, toEqual: true, timeout: 5))
        _ = reveal("progress-forecast-unknown", in: app, towardTop: true)
        XCTAssertFalse(app.descendants(matching: .any)["progress-forecast-estimate"].exists)
    }

    func testMissingPrerequisitesShowSavedKanjiWithoutADateInDarkLargeText() {
        let app = launch("activeMidLevel", largeText: true)
        defer { app.terminate() }
        openProgress(in: app)

        // The Level 4 catalog includes unassigned kanji with no component list.
        let message = reveal("progress-forecast-catalog", in: app)
        XCTAssertTrue(message.label.contains("Sync"))
        XCTAssertFalse(app.descendants(matching: .any)["progress-forecast-estimate"].exists)
        reveal("progress-forecast-details", in: app).tap()
        XCTAssertTrue(reveal("progress-forecast-unknown", in: app).label.contains("写"))
    }

    private func launch(_ scenario: String, largeText: Bool = false, completeLevel: Bool = false) -> XCUIApplication {
        continueAfterFailure = false
        let app = UITestApplicationFactory.make(appearance: largeText ? .dark : .light)
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated", "-FixtureAccountScenario", scenario,
            "-FixtureResetPersistentState"
        ]
        if completeLevel {
            app.launchArguments += ["-FixtureProgressRetainedActivity", "completeLevelKanji"]
        }
        if largeText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"]
        }
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launchEnvironment["IMIYOMI_EPHEMERAL_FIXTURE"] = "1"
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 5))
        return app
    }

    private func openProgress(in app: XCUIApplication) {
        let progress = app.tabBars.buttons["Progress"]
        XCTAssertTrue(progress.waitForExistence(timeout: 5))
        progress.tap()
        XCTAssertTrue(app.descendants(matching: .any)["progress-freshness"].waitForExistence(timeout: 5))
    }

    private func reveal(_ id: String, in app: XCUIApplication, towardTop: Bool = false) -> XCUIElement {
        reveal(app.descendants(matching: .any).matching(identifier: id).firstMatch, in: app, towardTop: towardTop)
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication, towardTop: Bool = false) -> XCUIElement {
        let scroll = app.scrollViews.firstMatch
        for _ in 0..<24 {
            if element.exists && element.isHittable { return element }
            let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: towardTop ? 0.3 : 0.75))
            let end = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: towardTop ? 0.75 : 0.3))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        XCTFail("Could not reach \(element)")
        return element
    }
}
