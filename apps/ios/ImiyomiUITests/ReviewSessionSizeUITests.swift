import UIKit
import XCTest

@MainActor
final class ReviewSessionSizeUITests: XCTestCase {
    private func openSizePicker(in app: XCUIApplication) {
        continueAfterFailure = false
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated", "-FixtureAccountScenario", "activeMidLevel",
            "-FixtureResetPersistentState", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ]
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launch()

        let reviews = app.tabBars.buttons["Reviews"]
        XCTAssertTrue(reviews.waitForExistence(timeout: 10))
        reviews.tap()
        XCTAssertTrue(app.staticTexts["24 questions left"].waitForExistence(timeout: 10))
        let size = app.buttons["review-session-size"]
        XCTAssertTrue(size.waitForExistence(timeout: 5))
        XCTAssertEqual(size.value as? String, "12 of 12 subjects")
        size.tap()
    }

    func testTappingCustomAtLargerTextFillsAndAppliesTheSubjectCount() {
        let app = UITestApplicationFactory.make(appearance: .dark)
        defer { app.terminate() }
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", UIContentSizeCategory.accessibilityMedium.rawValue]
        openSizePicker(in: app)

        let custom = app.textFields["review-size-custom"]
        for _ in 0..<3 where !custom.exists || !custom.isHittable { app.swipeUp() }
        XCTAssertTrue(custom.isHittable)
        // Tap the middle of the stacked row, without aiming at the trailing number.
        custom.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        custom.typeText("4")
        XCTAssertEqual(custom.value as? String, "4")
        let apply = app.buttons["review-size-apply"]
        XCTAssertTrue(apply.isEnabled)
        apply.tap()
        XCTAssertTrue(apply.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["8 questions left"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["review-session-size"].value as? String, "4 of 12 subjects")
    }

    func testOneSubjectLeavesElevenForTheNextSession() throws {
        let app = UITestApplicationFactory.make()
        defer { app.terminate() }
        openSizePicker(in: app)
        let reviews = app.tabBars.buttons["Reviews"]
        let size = app.buttons["review-session-size"]
        let ten = app.buttons["review-size-10"]
        XCTAssertTrue(ten.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["review-size-25"].exists)
        XCTAssertTrue(ten.wait(for: \.isHittable, toEqual: true, timeout: 5))
        try app.performAccessibilityAudit(for: [.contrast, .textClipped])
        ten.tap()
        let apply = app.buttons["review-size-apply"]
        XCTAssertEqual(apply.label, "Done")
        apply.tap()
        XCTAssertTrue(app.staticTexts["20 questions left"].waitForExistence(timeout: 5))
        XCTAssertTrue(apply.waitForNonExistence(timeout: 5))
        XCTAssertEqual(size.value as? String, "10 of 12 subjects")
        size.tap()
        let custom = app.textFields["review-size-custom"]
        XCTAssertTrue(custom.waitForExistence(timeout: 5))
        custom.tap()
        custom.typeText("1")
        apply.tap()
        XCTAssertTrue(apply.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["2 questions left"].waitForExistence(timeout: 5))

        // The canonical account disables shuffle. Its first kanji is 部.
        for answer in ["Part", "bu"] {
            let field = app.textFields["review-answer-field"]
            XCTAssertTrue(field.waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["部"].exists)
            field.tap()
            field.typeText(answer)
            let submit = app.buttons["review-submit-button"]
            UITestNativeControl.waitForSubmit(submit, above: app.keyboards.firstMatch)
            submit.tap()
            let result = app.descendants(matching: .any)["review-answer-result"].firstMatch
            XCTAssertTrue(result.waitForExistence(timeout: 5))
            XCTAssertEqual(result.label, "Correct")
            XCTAssertFalse(size.exists)
            app.buttons["review-next-button"].tap()
        }
        let today = app.buttons["review-completion-today-button"]
        XCTAssertTrue(today.waitForExistence(timeout: 5))
        today.tap()
        XCTAssertTrue(app.staticTexts["app-screen-title"].waitForExistence(timeout: 5))
        reviews.tap()
        XCTAssertTrue(app.staticTexts["22 questions left"].waitForExistence(timeout: 10))
        XCTAssertTrue(size.waitForExistence(timeout: 5))
        XCTAssertEqual(size.value as? String, "11 of 11 subjects")
        XCTAssertFalse(app.staticTexts["部"].exists)
    }
}
