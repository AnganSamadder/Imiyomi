import XCTest

@MainActor
final class LevelUpForecastUITests: XCTestCase {
    func testCurrentForecastExplainsTheEstimateAndFollowsLevelSelection() {
        let app = launch("activeMidLevel", completeLevel: true)
        defer { app.terminate() }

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
        _ = reveal("progress-forecast-catalog", in: app)
        XCTAssertFalse(app.descendants(matching: .any)["progress-forecast-target"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["progress-forecast-estimate"].exists)
        reveal("progress-forecast-details", in: app).tap()
        XCTAssertTrue(reveal("progress-forecast-reviews", in: app).label.contains("部"))
    }

    func testMissingPrerequisitesShowSavedKanjiWithoutADateInDarkLargeText() {
        let app = launch("activeMidLevel", largeText: true)
        defer { app.terminate() }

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
        app.launch()
        let progress = app.tabBars.buttons["Progress"]
        XCTAssertTrue(progress.waitForExistence(timeout: 5))
        progress.tap()
        XCTAssertTrue(app.descendants(matching: .any)["progress-freshness"].waitForExistence(timeout: 5))
        return app
    }

    private func reveal(_ id: String, in app: XCUIApplication, towardTop: Bool = false) -> XCUIElement {
        let element = app.descendants(matching: .any).matching(identifier: id).firstMatch
        let scroll = app.scrollViews.firstMatch
        for _ in 0..<16 {
            if element.exists && element.isHittable { return element }
            let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: towardTop ? 0.3 : 0.75))
            let end = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: towardTop ? 0.75 : 0.3))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        XCTFail("Could not reach \(id)")
        return element
    }
}
