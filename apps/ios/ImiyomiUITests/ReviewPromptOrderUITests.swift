import XCTest

@MainActor
final class ReviewPromptOrderUITests: XCTestCase {
    func test_readingFirstFromStudySettingsPairsTheSameKanjiAfterUndoAndRelaunch() {
        continueAfterFailure = false
        let app = UITestApplicationFactory.make(appearance: .dark)
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated", "-FixtureAccountScenario", "activeMidLevel",
            "-FixtureResetPersistentState", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ]
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launch()
        defer { app.terminate() }

        let settings = app.tabBars.buttons["Settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        settings.tap()
        let study = app.buttons["settings-study"]
        XCTAssertTrue(study.waitForExistence(timeout: 5))
        study.tap()
        let picker = app.buttons["settings-review-question-order"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        for _ in 0..<4 where !picker.isHittable { app.swipeUp() }
        XCTAssertTrue(picker.isHittable)
        picker.tap()
        let readingFirst = app.buttons["Paired, Reading First"]
        XCTAssertTrue(readingFirst.waitForExistence(timeout: 5))
        readingFirst.tap()
        let saved = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            picker.isEnabled && (picker.label.contains("Reading First") ||
                (picker.value as? String)?.contains("Reading First") == true)
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [saved], timeout: 5), .completed)

        let reviews = app.tabBars.buttons["Reviews"]
        reviews.tap()
        let field = app.textFields["review-answer-field"]
        let result = app.descendants(matching: .any)["review-answer-result"]
        for attempt in 0..<2 {
            XCTAssertTrue(app.staticTexts["Kanji Reading"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["部"].exists)
            XCTAssertTrue(field.waitForExistence(timeout: 5))
            field.tap()
            XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
            field.typeText("bu")
            XCTAssertEqual(field.value as? String, "ブ")
            app.keyboards.buttons["Go"].tap()
            XCTAssertTrue(result.waitForExistence(timeout: 5))
            XCTAssertEqual(result.label, "Correct")
            if attempt == 0 { app.buttons["review-undo-button"].tap() }
        }

        app.terminate()
        app.launchArguments.removeAll { $0 == "-FixtureResetPersistentState" }
        app.launch()
        XCTAssertTrue(reviews.waitForExistence(timeout: 10))
        reviews.tap()
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        app.buttons["review-next-button"].tap()
        XCTAssertTrue(app.staticTexts["Kanji Meaning"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["部"].exists)
        XCTAssertTrue(app.staticTexts["23 questions left"].exists)
        XCTAssertTrue(field.isEnabled)
    }
}
