import UIKit
import XCTest

@MainActor
final class ExtraStudySpellingUITests: XCTestCase {
    func testRetryMeaningTypoFromToday() throws {
        try retryTypo(appearance: .light)
    }

    func testRetryMeaningTypoInDarkModeAtLargerText() throws {
        try retryTypo(appearance: .dark, largerText: true)
    }

    func testSavedQuestionStaysReachableThroughRefreshFailure() {
        continueAfterFailure = false
        let app = UITestApplicationFactory.make(initialExtraStudy: true, appearance: .dark)
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario", "activeMidLevel", "-FixtureResetPersistentState",
            "-UIPreferredContentSizeCategoryName", UIContentSizeCategory.extraExtraExtraLarge.rawValue
        ]
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launch()
        defer { app.terminate() }
        let start = app.buttons["extra-study-recentMistakes"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.tap()
        let answer = app.textFields["extra-study-answer"]
        XCTAssertTrue(answer.waitForExistence(timeout: 5))
        answer.typeText("roo")
        XCTAssertEqual(answer.value as? String, "roo")
        app.terminate()

        app.launchArguments.removeAll { $0 == "-FixtureResetPersistentState" }
        app.launchArguments += ["-FixtureExtraStudyReadFailure", "serverError", "-FixtureExtraStudyReadFailureCount", "always"]
        app.launch()
        XCTAssertTrue(answer.waitForExistence(timeout: 5))
        let workload = app.staticTexts["extra-study-item-progress"]
        XCTAssertTrue(workload.waitForExistence(timeout: 5))
        XCTAssertTrue(workload.label.contains("count unavailable until queues refresh"))
        XCTAssertEqual(answer.value as? String, "roo")
        let keys = app.keyboards.firstMatch
        XCTAssertTrue(keys.waitForExistence(timeout: 5))
        app.typeText("m")
        XCTAssertEqual(answer.value as? String, "room")
        let check = app.buttons["extra-study-primary-action"]
        let bar = app.navigationBars["Extra Study"]
        let visible = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            let bottom = min(app.frame.maxY, keys.frame.minY)
            let button = check.frame
            let field = answer.frame
            return !field.isEmpty && !button.isEmpty && answer.isHittable && check.isHittable
                && check.isEnabled && field.minY >= bar.frame.maxY - 1
                && field.maxY <= button.minY && button.maxY <= bottom
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [visible], timeout: 5), .completed)
        XCTAssertEqual(app.staticTexts["extra-study-question-progress"].label, "Questions: 0 of 2 complete")
        check.tap()
        XCTAssertTrue(app.staticTexts["extra-study-correct"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["extra-study-question-progress"].label, "Questions: 1 of 2 complete")
        let retry = app.buttons["Retry Queue Refresh"]
        for _ in 0..<4 {
            if retry.exists && retry.isHittable { break }
            app.swipeDown()
        }
        XCTAssertTrue(retry.exists && retry.isHittable)
    }

    private func retryTypo(appearance: UITestAppearance, largerText: Bool = false) throws {
        continueAfterFailure = false
        let app = UITestApplicationFactory.make(appearance: appearance)
        if largerText {
            app.launchArguments += [
                "-UIPreferredContentSizeCategoryName", UIContentSizeCategory.extraExtraExtraLarge.rawValue
            ]
        }
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario", "activeMidLevel", "-FixtureResetPersistentState"
        ]
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launchEnvironment["IMIYOMI_EPHEMERAL_FIXTURE"] = "1"
        app.launch()
        defer { app.terminate() }

        // The ordinary active account starts Recent Mistakes with 部 (Part).
        let practice = app.buttons["dashboard-extra-study-recentMistakes"]
        XCTAssertTrue(practice.waitForExistence(timeout: 5))
        for _ in 0..<16 where !practice.isHittable { app.swipeUp() }
        XCTAssertTrue(practice.isHittable)
        practice.tap()

        let field = app.textFields["extra-study-answer"]
        let progress = app.staticTexts["extra-study-question-progress"]
        let action = app.buttons["extra-study-primary-action"]
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        XCTAssertTrue(action.exists)
        XCTAssertFalse(action.isEnabled)
        try app.performAccessibilityAudit(for: [.contrast, .textClipped])
        XCTAssertTrue(app.buttons["extra-study-hide-keyboard"].isHittable)
        let initialProgress = progress.label
        app.typeText("partt")
        let spelling = app.descendants(matching: .any).matching(identifier: "extra-study-spelling-menu").firstMatch
        XCTAssertTrue(spelling.waitForExistence(timeout: 5))
        spelling.tap()
        let option = app.buttons["Require exact spelling"]
        XCTAssertTrue(option.waitForExistence(timeout: 5))
        XCTAssertFalse(option.isSelected)
        option.tap()
        XCTAssertTrue(option.waitForNonExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, "partt")
        XCTAssertEqual(progress.label, initialProgress)
        if keyboard.exists { UITestNativeControl.waitForSubmit(action, above: keyboard) }
        XCTAssertTrue(action.isHittable)
        action.tap()

        XCTAssertTrue(app.staticTexts["extra-study-guidance"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["extra-study-correct"].exists)
        XCTAssertFalse(app.staticTexts["extra-study-incorrect"].exists)
        XCTAssertEqual(progress.label, initialProgress)
        XCTAssertEqual(action.label, "Edit Answer")
        let guidance = app.staticTexts["extra-study-guidance"]
        XCTAssertTrue(guidance.label.contains("Check your spelling"))
        XCTAssertTrue(action.wait(for: \.isHittable, toEqual: true, timeout: 5))
        let done = app.buttons["presented-route-dismiss"]
        XCTAssertEqual(done.label, "Done")
        XCTAssertTrue(done.isHittable)
        let heading = app.staticTexts["Recent Mistakes"].firstMatch
        XCTAssertTrue(heading.waitForExistence(timeout: 5))
        let bar = app.navigationBars["Extra Study"]
        XCTAssertTrue(bar.exists)
        XCTAssertGreaterThanOrEqual(heading.frame.minY, bar.frame.maxY - 1)
        try app.performAccessibilityAudit(for: [.contrast, .textClipped])
        action.tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, "partt")
        app.typeText(XCUIKeyboardKey.delete.rawValue)
        XCTAssertEqual(field.value as? String, "part")
        UITestNativeControl.waitForSubmit(action, above: keyboard)
        action.tap()
        XCTAssertTrue(app.staticTexts["extra-study-correct"].waitForExistence(timeout: 5))
        XCTAssertNotEqual(progress.label, initialProgress)
        action.tap()
        XCTAssertTrue(app.buttons["extra-study-kana-chart-button"].waitForExistence(timeout: 5))
        XCTAssertFalse(spelling.exists)

        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 5))
    }
}
