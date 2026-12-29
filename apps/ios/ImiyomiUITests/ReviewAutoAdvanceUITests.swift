import XCTest

@MainActor
final class ReviewAutoAdvanceUITests: XCTestCase {
    func test_exactPairAdvancesAfterPauseUndoAndTypoFeedback() {
        continueAfterFailure = false
        let app = UITestApplicationFactory.make(
            authenticated: true, initialSettings: true, scenario: "reviewVocabulary", appearance: .dark
        )
        app.launchArguments += ["-FixtureOnlineOnly", "-FixtureReviewTerminalN", "-FixtureResetPersistentState"]
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launch()
        defer { app.terminate() }

        let study = app.buttons["settings-study"]
        XCTAssertTrue(study.waitForExistence(timeout: 5))
        study.tap()
        let toggle = app.switches["settings-review-auto-advance"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        for _ in 0..<8 where !toggle.isHittable { app.swipeUp() }
        XCTAssertTrue(toggle.isHittable)
        XCTAssertEqual(toggle.value as? String, "0")
        UITestNativeControl.toggle(toggle)
        let saved = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            toggle.isEnabled && toggle.value as? String == "1"
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [saved], timeout: 5), .completed)

        app.tabBars.buttons["Reviews"].tap()
        let field = app.textFields["review-answer-field"]
        let pause = app.buttons["review-auto-advance-pause"]
        let undo = app.buttons["review-undo-button"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertEqual(field.placeholderValue, "Enter meaning")
        field.tap()
        field.typeText("Bokk\n")
        let hint = app.descendants(matching: .any)["review-answer-hint"].firstMatch
        XCTAssertTrue(hint.waitForExistence(timeout: 5))
        XCTAssertFalse(pause.exists)
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        undo.tap()

        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Book\n")
        XCTAssertTrue(pause.waitForExistence(timeout: 5))
        pause.tap()
        XCTAssertTrue(pause.waitForNonExistence(timeout: 5))
        XCTAssertFalse(field.waitForExistence(timeout: 3), "Pause should hold feedback past the deadline")
        XCTAssertTrue(undo.isHittable)
        undo.tap()

        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Book")
        let submit = app.buttons["review-submit-button"]
        UITestNativeControl.waitForSubmit(submit, above: app.keyboards.firstMatch)
        submit.tap()
        XCTAssertTrue(pause.waitForExistence(timeout: 5))
        XCTAssertTrue(field.waitForExistence(timeout: 6))
        XCTAssertEqual(field.placeholderValue, "Enter reading")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        // Type immediately into the automatically focused field, including the final n.
        field.typeText("hon\n")
        XCTAssertTrue(app.buttons["review-pronunciation-audio-button"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Review session complete"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.staticTexts["External network requests are disabled for UI tests"].exists)
    }
}
