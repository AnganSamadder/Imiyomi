import XCTest

@MainActor
final class ReviewWidgetPreviewUITests: XCTestCase {
    func testPreviewHidesDetailsAndRecoversWithoutChangingTheAccount() {
        continueAfterFailure = false
        let app = UITestApplicationFactory.make()
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated", "-FixtureAccountScenario", "activeMidLevel",
            "-FixtureResetPersistentState", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ]
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launch()
        defer { app.terminate() }

        let reviews = app.scrollViews.buttons["Reviews"]
        expectDashboardCount(on: reviews)
        app.tabBars.buttons["Settings"].tap()
        let link = app.buttons["settings-review-widget"]
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        for _ in 0..<8 where !link.isHittable { app.swipeUp() }
        XCTAssertTrue(link.isHittable)
        link.tap()
        let face = app.descendants(matching: .any)["review-widget-face"]
        expectLabel("due now", on: face)
        XCTAssertTrue(face.label.contains("18"))
        XCTAssertTrue(face.label.contains("Next batch"))
        XCTAssertTrue(face.label.contains("Updated"))

        let privacy = app.switches["review-widget-privacy"]
        UITestNativeControl.toggle(privacy)
        expectLabel("Details hidden", on: face)
        XCTAssertFalse(face.label.contains("18"))
        XCTAssertFalse(face.label.contains("Next batch"))
        XCTAssertFalse(face.label.contains("Updated"))
        UITestNativeControl.toggle(privacy)
        expectLabel("due now", on: face)

        let picker = app.buttons["review-widget-sample"]
        picker.tap()
        app.buttons["Nothing scheduled"].tap()
        expectLabel("No upcoming reviews", on: face)
        picker.tap()
        app.buttons["Out of date"].tap()
        expectLabel("Out of date", on: face)
        XCTAssertFalse(face.label.contains("due now"))
        app.buttons["review-widget-refresh"].tap()
        expectLabel("due now", on: face)

        app.navigationBars["Review Widget"].buttons.element(boundBy: 0).tap()
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        XCTAssertTrue(app.tabBars.buttons["Settings"].isSelected)
        app.tabBars.buttons["Today"].tap()
        expectDashboardCount(on: reviews)
    }

    private func expectDashboardCount(on reviews: XCUIElement) {
        let loaded = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true AND value == %@", "12 available"),
            object: reviews
        )
        XCTAssertEqual(XCTWaiter.wait(for: [loaded], timeout: 10), .completed)
    }

    private func expectLabel(_ text: String, on element: XCUIElement) {
        let updated = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", text),
                                                object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [updated], timeout: 5), .completed)
    }
}
