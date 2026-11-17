import XCTest

@MainActor
final class RadicalArtworkUITests: XCTestCase {
    func test_imageRadicalReviewHidesAnswerAcrossAppearancesAndLargerText() {
        for arguments in [["-AppleInterfaceStyle", "Light"], ["-AppleInterfaceStyle", "Dark"],
                          ["-AppleInterfaceStyle", "Dark", "-UIPreferredContentSizeCategoryName",
                           "UICTContentSizeCategoryAccessibilityM"]] {
            let app = launch(arguments: arguments)
            defer { app.terminate() }
            let heading = app.descendants(matching: .any).matching(identifier: "app-screen-title").firstMatch
            XCTAssertTrue(heading.waitForExistence(timeout: 5))
            XCTAssertEqual(heading.label, "Radical, image character")
            XCTAssertFalse(app.staticTexts["pope"].exists)
            XCTAssertFalse(app.staticTexts["Pope"].exists)
            let capture = XCTAttachment(screenshot: app.screenshot())
            capture.name = "Image radical review \(arguments.joined(separator: " "))"
            capture.lifetime = .keepAlways
            add(capture)
        }
    }

    func test_corruptImageExposesAccessibleRetryWithoutRevealingAnswer() {
        let app = launch(arguments: ["-FixtureReviewImageRadicalCorrupt"])
        defer { app.terminate() }
        let retry = app.buttons["Retry character image"]
        XCTAssertTrue(retry.waitForExistence(timeout: 5))
        XCTAssertTrue(retry.isHittable)
        retry.tap()
        XCTAssertTrue(retry.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["pope"].exists)
        XCTAssertTrue(app.textFields["review-answer-field"].exists)
    }

    private func launch(arguments: [String]) -> XCUIApplication {
        let app = UITestApplicationFactory.make(authenticated: true, scenario: "activeMidLevel",
            appearance: arguments.contains("Dark") ? .dark : .light)
        app.launchArguments += ["-FixtureAccount", "-FixtureAccountAuthenticated",
            "-FixtureResetPersistentState", "-FixtureReviewSingleRadical", "-FixtureReviewImageRadical"] + arguments
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launch()
        let reviews = app.tabBars.buttons["Reviews"]
        XCTAssertTrue(reviews.waitForExistence(timeout: 5))
        reviews.tap()
        XCTAssertTrue(app.textFields["review-answer-field"].waitForExistence(timeout: 5))
        return app
    }
}
