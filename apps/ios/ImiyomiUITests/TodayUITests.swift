import XCTest
import UIKit

@MainActor
final class TodayUITests: FixtureUITestCase {
    func testLoadingCompletesWithStaticAccessibleCounts() {
        let app = launchFixture("todaySuspended")
        openToday(app)
        XCTAssertTrue(metric("today-loading", app).waitForExistence(timeout: 5))
        XCTAssertEqual(metric("today-lessons-count", app).value as? String, "Loading")
        completeCurrent(app)
        assertCounts(2, 3, app)
        XCTAssertFalse(app.buttons["today-lessons-count"].exists)
        XCTAssertFalse(app.buttons["today-reviews-count"].exists)
        XCTAssertTrue(app.buttons["today-account-button"].exists)
    }

    func testEmptyAndInitialFailureRetry() {
        let empty = launchFixture("todayEmpty")
        openToday(empty)
        assertCounts(0, 0, empty)
        XCTAssertTrue(empty.staticTexts["today-empty"].exists)
        finishFixture()
        let app = launchFixture("todayInitialFailure")
        openToday(app)
        XCTAssertTrue(app.staticTexts["today-error"].waitForExistence(timeout: 5))
        XCTAssertEqual(metric("today-lessons-count", app).value as? String, "Unavailable")
        app.buttons["today-refresh-button"].tap()
        assertCounts(2, 3, app)
        XCTAssertFalse(app.staticTexts["today-error"].exists)
    }

    func testRefreshFailureRetainsCountsAndLastSuccessfulDate() {
        let app = launchFixture("todayRefreshFailure")
        openToday(app)
        assertCounts(2, 3, app)
        let previous = app.staticTexts["today-last-update"].label
        app.buttons["today-refresh-button"].tap()
        XCTAssertTrue(app.staticTexts["today-error"].waitForExistence(timeout: 5))
        assertCounts(2, 3, app)
        XCTAssertEqual(app.staticTexts["today-last-update"].label, previous)
        XCTAssertEqual(app.buttons["today-refresh-button"].label, "Retry")
    }

    func testCooldownAndAvailabilityRespondToExplicitTimeChange() {
        let cooldown = launchFixture("todayCooldown")
        openToday(cooldown)
        XCTAssertTrue(cooldown.staticTexts["today-retry-deadline"].waitForExistence(timeout: 5))
        XCTAssertFalse(cooldown.buttons["today-refresh-button"].isEnabled)
        cooldown.buttons["fixture-summary-advance-time"].tap()
        waitForEnabled(cooldown.buttons["today-refresh-button"])
        XCTAssertFalse(cooldown.staticTexts["today-retry-deadline"].exists)
        cooldown.buttons["today-refresh-button"].tap()
        assertCounts(2, 3, cooldown)
        finishFixture()
        let app = launchFixture("todayClock")
        openToday(app)
        assertCounts(0, 0, app)
        app.buttons["fixture-summary-advance-time"].tap()
        assertCounts(2, 3, app)
        XCTAssertEqual(app.staticTexts["fixture-summary-requests"].label, "Summary requests: 1")
    }

    func testReplacementClearsPendingReadAndRejectsLateOldCounts() {
        let app = launchFixture("todayReplacement")
        openToday(app)
        XCTAssertTrue(metric("today-loading", app).waitForExistence(timeout: 5))
        app.buttons["today-account-button"].tap()
        enterToken("fixture-replacement-token", in: app)
        confirmTokenReplacement(in: app)
        waitForEnabled(app.buttons["authentication-continue"])
        app.navigationBars["Account"].buttons.element(boundBy: 0).tap()
        XCTAssertTrue(metric("today-loading", app).waitForExistence(timeout: 5))
        XCTAssertEqual(metric("today-lessons-count", app).value as? String, "Loading")
        completeCurrent(app)
        assertCounts(6, 7, app)
        app.buttons["fixture-summary-release-old"].tap()
        assertCounts(6, 7, app)
        XCTAssertEqual(app.staticTexts["fixture-summary-requests"].label, "Summary requests: 2")
    }

    func testFailedSaveAndDeleteClearCountsBeforeRetainedAccountRebind() {
        for scenario in ["todaySaveFailure", "todayDeleteFailure"] {
            let app = launchFixture(scenario)
            openToday(app)
            completeCurrent(app)
            assertCounts(2, 3, app)
            // Suspend a refresh before the real account transaction invokes cleanup.
            app.buttons["today-refresh-button"].tap()
            XCTAssertTrue(metric("today-refreshing", app).waitForExistence(timeout: 5))
            app.buttons["today-account-button"].tap()
            if scenario == "todaySaveFailure" {
                enterToken("fixture-replacement-token", in: app)
                confirmTokenReplacement(in: app)
            } else {
                app.buttons["authentication-sign-out"].tap()
                app.buttons["Sign Out and Clear Account Data"].tap()
            }
            XCTAssertTrue(app.staticTexts["authentication-transaction-error"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["authentication-connected"].exists)
            app.buttons["fixture-today-state"].tap()
            XCTAssertEqual(app.buttons["fixture-today-state"].value as? String,
                           "revision=1; state=idle; counts=cleared")
            app.navigationBars["Account"].buttons.element(boundBy: 0).tap()
            XCTAssertTrue(metric("today-loading", app).waitForExistence(timeout: 5))
            XCTAssertEqual(metric("today-lessons-count", app).value as? String, "Loading")
            XCTAssertFalse(app.staticTexts["today-last-update"].exists)
            app.buttons["fixture-summary-release-old"].tap()
            XCTAssertEqual(metric("today-lessons-count", app).value as? String, "Loading")
            completeCurrent(app)
            assertCounts(2, 3, app)
            XCTAssertEqual(app.staticTexts["fixture-summary-requests"].label, "Summary requests: 3")
            finishFixture()
        }
    }

    func testSignOutRemovesTodayRouteAndKeepsKanaAvailable() {
        let app = launchFixture("todayCounts")
        openToday(app)
        assertCounts(2, 3, app)
        app.buttons["today-account-button"].tap()
        app.buttons["authentication-sign-out"].tap()
        app.buttons["Sign Out and Clear Account Data"].tap()
        backToKana(app)
        XCTAssertFalse(app.buttons["today-open-button"].exists)
        app.buttons["kana-chart-open-button"].tap()
        XCTAssertTrue(app.buttons["review-kana-あ"].waitForExistence(timeout: 5))
    }

    func testForegroundRefreshAndLargeTextAccessibility() throws {
        let app = launchFixture("todayCounts", presentationArguments: [
            "-AppleInterfaceStyle", "Dark",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ])
        openToday(app)
        assertCounts(2, 3, app)
        let requests = app.staticTexts["fixture-summary-requests"]
        // List creates lower rows lazily at maximum text size.
        var scrollsToCounter = 0
        for _ in 0..<8 {
            if requests.isHittable { break }
            app.swipeUp()
            scrollsToCounter += 1
        }
        XCTAssertTrue(requests.isHittable, "The request counter must be reachable before backgrounding.")
        XCTAssertEqual(requests.label, "Summary requests: 1")
        XCUIDevice.shared.press(.home)
        app.activate()
        let secondRead = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label == %@", "Summary requests: 2"),
            object: app.staticTexts["fixture-summary-requests"]
        )
        XCTAssertEqual(XCTWaiter.wait(for: [secondRead], timeout: 5), .completed)
        // Reverse the discovery scrolls and settle at the top before the same full audit.
        for _ in 0...scrollsToCounter { app.swipeDown() }
        XCTAssertTrue(metric("today-lessons-count", app).isHittable)
        XCTAssertTrue(metric("today-reviews-count", app).isHittable)
        let evidence = app.buttons["fixture-today-state"]
        XCTAssertTrue(evidence.isHittable)
        let maximumBodyFont = UIFont.preferredFont(
            forTextStyle: .body,
            compatibleWith: UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge)
        )
        XCTAssertGreaterThanOrEqual(evidence.frame.height, maximumBodyFont.lineHeight - 1,
                                    "The wrapped fixture label must not be compressed into a 44-point footer.")
        XCTAssertGreaterThanOrEqual(evidence.frame.minY, app.frame.minY)
        XCTAssertLessThanOrEqual(evidence.frame.maxY, app.frame.maxY)
        evidence.tap()
        XCTAssertEqual(evidence.value as? String, "revision=0; state=loaded; counts=retained")
        try app.performAccessibilityAudit()
    }

    private func completeCurrent(_ app: XCUIApplication) {
        waitForEnabled(app.buttons["fixture-summary-complete"])
        app.buttons["fixture-summary-complete"].tap()
    }

    private func openToday(_ app: XCUIApplication) {
        XCTAssertTrue(app.buttons["today-open-button"].waitForExistence(timeout: 5))
        app.buttons["today-open-button"].tap()
        XCTAssertTrue(app.navigationBars["Today"].waitForExistence(timeout: 5))
    }

    private func metric(_ id: String, _ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func assertCounts(_ lessons: Int, _ reviews: Int, _ app: XCUIApplication) {
        for (id, count) in [("today-lessons-count", lessons), ("today-reviews-count", reviews)] {
            let expected = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "value == %@", "\(count) available"), object: metric(id, app)
            )
            XCTAssertEqual(XCTWaiter.wait(for: [expected], timeout: 5), .completed)
        }
    }
}
