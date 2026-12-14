import XCTest

@MainActor
final class ScreenTransitionUITests: XCTestCase {
    func testTabsAndKeyboardPreserveDraft_light() { exercise(appearance: .light) }
    func testTabsAndKeyboardPreserveDraft_dark() { exercise(appearance: .dark) }
    func testTabsAndKeyboardPreserveDraft_largerText() { exercise(appearance: .dark, largerText: true) }

    private func exercise(appearance: UITestAppearance, largerText: Bool = false) {
        continueAfterFailure = false
        let app = UITestApplicationFactory.make(authenticated: true, scenario: "highWorkload", appearance: appearance)
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated", "-FixtureAccountScenario", "highWorkload",
            "-FixtureResetPersistentState"
        ]
        if largerText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launch()
        defer { app.terminate() }
        let tabs = app.tabBars
        XCTAssertTrue(tabs.buttons["Reviews"].waitForExistence(timeout: 10))
        tabs.buttons["Reviews"].tap()
        let field = app.textFields["review-answer-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["200 questions left"].waitForExistence(timeout: 5))
        field.tap()
        field.typeText("draft")
        let draft = field.value as? String
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        let top = app.navigationBars.firstMatch.frame.maxY + 25
        let bottom = app.keyboards.firstMatch.frame.minY - 25
        let start = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 8, dy: top))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: bottom - top)))
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        for _ in 0..<2 {
            for title in ["Progress", "Settings", "Lessons", "Today"] {
                tabs.buttons[title].tap()
                if title == "Lessons" {
                    XCTAssertTrue(app.buttons["lesson-next-subject-button"].waitForExistence(timeout: 5))
                } else {
                    XCTAssertEqual(app.staticTexts["app-screen-title"].label, title)
                }
            }
        }
        tabs.buttons["Reviews"].tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, draft)
        XCTAssertFalse(app.staticTexts["review-answer-result"].exists)
        field.tap()
        field.typeText("x")
        XCTAssertNotEqual(field.value as? String, draft)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "screen-transitions-\(appearance.rawValue)-\(largerText ? "large" : "standard")"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
