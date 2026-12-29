import UIKit
import XCTest

@MainActor
final class ReviewSessionPaceUITests: XCTestCase {
    private func openSessionSize(in app: XCUIApplication) {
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
        size.tap()
    }

    func testEstimatedWorkloadFitsAtAccessibilitySizeInDarkMode() throws {
        let app = UITestApplicationFactory.make(appearance: .dark)
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", UIContentSizeCategory.accessibilityMedium.rawValue]
        defer { app.terminate() }
        openSessionSize(in: app)

        let estimate = app.buttons["review-size-five-minutes"]
        XCTAssertTrue(estimate.wait(for: \.isHittable, toEqual: true, timeout: 5))
        estimate.tap()
        let pace = app.buttons["review-size-pace"]
        XCTAssertTrue(pace.waitForExistence(timeout: 5))
        XCTAssertTrue(estimate.isSelected)
        XCTAssertTrue((estimate.value as? String)?.hasPrefix("8 subjects. We estimate 15 seconds") == true)
        try app.performAccessibilityAudit(for: [.contrast, .textClipped])
        let apply = app.buttons["review-size-apply"]
        apply.tap()
        XCTAssertTrue(app.staticTexts["16 questions left"].waitForExistence(timeout: 5))
    }

    func testPaceUpdatesTheEstimateAndCancelKeepsTheAppliedPace() throws {
        let app = UITestApplicationFactory.make(appearance: .light)
        defer { app.terminate() }
        openSessionSize(in: app)
        let size = app.buttons["review-session-size"]
        let estimate = app.buttons["review-size-five-minutes"]
        let pace = app.buttons["review-size-pace"]
        let apply = app.buttons["review-size-apply"]
        XCTAssertTrue(estimate.waitForExistence(timeout: 5))
        XCTAssertFalse(pace.exists)
        estimate.tap()
        XCTAssertTrue(pace.waitForExistence(timeout: 5))
        try app.performAccessibilityAudit(for: [.contrast, .textClipped])
        pace.tap()
        let thirty = app.buttons["30 seconds"]
        XCTAssertTrue(thirty.waitForExistence(timeout: 5))
        thirty.tap()
        XCTAssertTrue((estimate.value as? String)?.hasPrefix("4 subjects. We estimate 30 seconds") == true)
        apply.tap()
        XCTAssertTrue(apply.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["8 questions left"].waitForExistence(timeout: 5))

        size.tap()
        XCTAssertTrue(pace.waitForExistence(timeout: 5))
        pace.tap()
        let ten = app.buttons["10 seconds"]
        XCTAssertTrue(ten.waitForExistence(timeout: 5))
        ten.tap()
        XCTAssertTrue((estimate.value as? String)?.hasPrefix("12 subjects. We estimate 10 seconds") == true)
        let cancel = app.buttons["review-size-cancel"]
        XCTAssertEqual(cancel.label, "Cancel")
        cancel.tap()
        XCTAssertTrue(apply.waitForNonExistence(timeout: 5))
        XCTAssertEqual(size.value as? String, "4 of 12 subjects")
        size.tap()
        XCTAssertTrue(pace.waitForExistence(timeout: 5))
        XCTAssertTrue(estimate.isSelected)
        XCTAssertTrue((estimate.value as? String)?.hasPrefix("4 subjects. We estimate 30 seconds") == true)
    }

    func testFiveMinuteEstimateCanBeAppliedAndOverridden() {
        let app = UITestApplicationFactory.make(appearance: .dark)
        defer { app.terminate() }
        openSessionSize(in: app)
        let size = app.buttons["review-session-size"]
        let estimate = app.buttons["review-size-five-minutes"]
        XCTAssertTrue(estimate.waitForExistence(timeout: 5))
        XCTAssertEqual(estimate.label, "I have five minutes")
        XCTAssertEqual(estimate.value as? String,
                       "8 subjects. We estimate 15 seconds per question and leave a minute for retries. No timer or cutoff.")
        XCTAssertFalse(estimate.isSelected)
        estimate.tap()
        XCTAssertTrue(estimate.isSelected)
        let apply = app.buttons["review-size-apply"]
        apply.tap()
        XCTAssertTrue(apply.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["16 questions left"].waitForExistence(timeout: 5))
        XCTAssertEqual(size.value as? String, "8 of 12 subjects")
        XCTAssertEqual(app.buttons["review-wrap-up-button"].value as? String, "Off")

        size.tap()
        let disclosure = app.descendants(matching: .any).matching(identifier: "review-filter-disclosure").firstMatch
        XCTAssertTrue(disclosure.waitForExistence(timeout: 5))
        disclosure.tap()
        for id in ["review-filter-minimum", "review-filter-maximum"] {
            let picker = app.buttons[id]
            XCTAssertTrue(picker.waitForExistence(timeout: 5))
            picker.tap()
            let level = app.buttons["Level 4"]
            XCTAssertTrue(level.waitForExistence(timeout: 5))
            level.tap()
        }
        XCTAssertTrue(app.buttons["review-size-4"].waitForExistence(timeout: 5))
        XCTAssertTrue(estimate.isSelected)
        XCTAssertTrue((estimate.value as? String)?.hasPrefix("4 subjects.") == true)
        apply.tap()
        XCTAssertTrue(apply.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["8 questions left"].waitForExistence(timeout: 5))
        XCTAssertEqual(size.value as? String, "4 of 12 subjects")

        size.tap()
        let clear = app.buttons["review-filter-clear"]
        XCTAssertTrue(clear.waitForExistence(timeout: 5))
        XCTAssertTrue(estimate.isSelected)
        XCTAssertFalse(app.buttons["review-size-4"].isSelected)
        clear.tap()
        XCTAssertTrue(app.buttons["review-size-12"].waitForExistence(timeout: 5))
        XCTAssertTrue((estimate.value as? String)?.hasPrefix("8 subjects.") == true)
        apply.tap()
        XCTAssertTrue(apply.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["16 questions left"].waitForExistence(timeout: 5))
        XCTAssertEqual(size.value as? String, "8 of 12 subjects")

        size.tap()
        let ten = app.buttons["review-size-10"]
        XCTAssertTrue(ten.waitForExistence(timeout: 5))
        XCTAssertTrue(estimate.isSelected)
        ten.tap()
        XCTAssertFalse(estimate.isSelected)
        XCTAssertTrue(app.buttons["review-size-pace"].waitForNonExistence(timeout: 5))
        apply.tap()
        XCTAssertTrue(apply.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["20 questions left"].waitForExistence(timeout: 5))
        XCTAssertEqual(size.value as? String, "10 of 12 subjects")
    }
}
