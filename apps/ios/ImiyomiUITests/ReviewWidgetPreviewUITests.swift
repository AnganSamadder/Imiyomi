import UIKit
import XCTest

@MainActor
final class ReviewWidgetPreviewUITests: XCTestCase {
    func testPreviewHidesDetailsAndRecoversWithoutChangingTheAccount() throws {
        let app = launch(appearance: .light, textSize: .large)
        defer { app.terminate() }

        let reviews = app.scrollViews.buttons["Reviews"]
        expectDashboardCount(on: reviews)
        let face = openPreview(in: app)
        XCTAssertTrue(face.label.contains("18"))
        XCTAssertTrue(face.label.contains("Next batch"))
        XCTAssertTrue(face.label.contains("Updated"))

        let privacy = app.switches["review-widget-privacy"]
        UITestNativeControl.toggle(privacy)
        expectPrivateFace(face)
        UITestNativeControl.toggle(privacy)
        expectLabel("due now", on: face)

        let picker = app.buttons["review-widget-sample"]
        picker.tap()
        app.buttons["Caught up"].tap()
        expectLabel("0 due now", on: face)
        XCTAssertTrue(face.label.contains("Next batch"))
        picker.tap()
        app.buttons["Nothing scheduled"].tap()
        expectLabel("No upcoming reviews", on: face)
        picker.tap()
        app.buttons["Out of date"].tap()
        expectLabel("Out of date", on: face)
        XCTAssertFalse(face.label.contains("due now"))
        let refresh = app.buttons["review-widget-refresh"]
        refresh.tap()
        expectLabel("due now", on: face)

        picker.tap()
        app.buttons["No data"].tap()
        expectLabel("No review data", on: face)
        UITestNativeControl.toggle(privacy)
        expectPrivateFace(face)
        refresh.tap()
        XCTAssertTrue(refresh.waitForNonExistence(timeout: 5))
        expectPrivateFace(face)
        UITestNativeControl.toggle(privacy)
        expectLabel("18 due now", on: face)
        try auditPreview(face, in: app, name: "Current reviews in light appearance")

        app.navigationBars["Review Widget"].buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["settings-review-widget"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.tabBars.buttons["Settings"].isSelected)
        app.tabBars.buttons["Today"].tap()
        expectDashboardCount(on: reviews)
    }

    func testStalePreviewRemainsReadableInDarkModeWithLargeText() throws {
        let app = launch(appearance: .dark, textSize: .accessibilityMedium)
        defer { app.terminate() }

        let face = openPreview(in: app)
        app.buttons["review-widget-sample"].tap()
        app.buttons["Out of date"].tap()
        expectLabel("Out of date", on: face)
        try auditPreview(face, in: app, name: "Stale reviews in dark appearance with large text")
    }

    private func launch(appearance: UITestAppearance, textSize: UIContentSizeCategory) -> XCUIApplication {
        continueAfterFailure = false
        let app = UITestApplicationFactory.make(appearance: appearance)
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated", "-FixtureAccountScenario", "activeMidLevel",
            "-FixtureResetPersistentState", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-UIPreferredContentSizeCategoryName", textSize.rawValue
        ]
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launch()
        return app
    }

    private func openPreview(in app: XCUIApplication) -> XCUIElement {
        let settings = app.tabBars.buttons["Settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        settings.tap()
        let link = app.buttons["settings-review-widget"]
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        for _ in 0..<8 where !link.isHittable { app.swipeUp() }
        XCTAssertTrue(link.isHittable)
        link.tap()
        let face = app.descendants(matching: .any)["review-widget-face"]
        expectLabel("due now", on: face)
        return face
    }

    private func auditPreview(_ face: XCUIElement, in app: XCUIApplication, name: String) throws {
        let note = app.staticTexts["review-widget-preview-note"]
        XCTAssertTrue(face.label.contains("Updated"))
        XCTAssertTrue(face.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertTrue(note.wait(for: \.isHittable, toEqual: true, timeout: 5))
        let capture = XCTAttachment(screenshot: app.screenshot())
        capture.name = name
        capture.lifetime = .keepAlways
        add(capture)
        try app.performAccessibilityAudit(for: [.contrast, .textClipped])
    }

    private func expectPrivateFace(_ face: XCUIElement) {
        expectLabel("Details hidden", on: face)
        XCTAssertFalse(face.label.contains("18"))
        XCTAssertFalse(face.label.contains("Next batch"))
        XCTAssertFalse(face.label.contains("Updated"))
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
