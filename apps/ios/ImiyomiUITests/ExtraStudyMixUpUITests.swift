import XCTest

@MainActor
final class ExtraStudyMixUpUITests: XCTestCase {
    func testWrongMeaningOpensPrivatePairAndReturnsToOriginalRetry() {
        continueAfterFailure = false
        let app = UITestApplicationFactory.make()
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated", "-FixtureAccountScenario", "activeMidLevel",
            "-FixtureResetPersistentState"
        ]
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launchEnvironment["IMIYOMI_EPHEMERAL_FIXTURE"] = "1"
        app.launch()
        defer { app.terminate() }
        XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 5))
        let mistakes = app.buttons["dashboard-extra-study-recentMistakes"]
        LessonUITestViewport.reveal(mistakes, in: app)
        mistakes.tap()

        let prompt = app.descendants(matching: .any)["extra-study-prompt"]
        XCTAssertTrue(prompt.waitForExistence(timeout: 5))
        XCTAssertEqual(prompt.label, "部")
        let entry = app.buttons["extra-study-mix-up"]
        XCTAssertFalse(entry.exists)
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        let spelling = app.descendants(matching: .any).matching(identifier: "extra-study-spelling-menu").firstMatch
        XCTAssertTrue(spelling.waitForExistence(timeout: 5))
        spelling.tap()
        let exact = app.buttons["Require exact spelling"]
        XCTAssertTrue(exact.waitForExistence(timeout: 5))
        XCTAssertFalse(exact.isSelected)
        exact.tap()
        XCTAssertTrue(exact.waitForNonExistence(timeout: 5))
        if !app.keyboards.firstMatch.exists { app.textFields["extra-study-answer"].tap() }
        submit("roof", in: app, field: "extra-study-answer")
        let incorrect = app.staticTexts["extra-study-incorrect"]
        XCTAssertTrue(incorrect.waitForExistence(timeout: 5))
        let progress = app.staticTexts["extra-study-question-progress"].label
        LessonUITestViewport.reveal(entry, in: app)
        entry.tap()
        let practice = app.buttons["mix-up-practice-11"]
        XCTAssertTrue(practice.waitForExistence(timeout: 5))
        XCTAssertTrue(practice.label.contains("Kanji 屋"))
        XCTAssertTrue(practice.label.contains("Kanji 部"))
        let match = app.descendants(matching: .any)["mix-up-item-11"]
        XCTAssertTrue(match.label.contains("屋"))
        XCTAssertTrue(match.label.contains("Roof"))
        practice.tap()

        submit("part", in: app)
        XCTAssertTrue(app.descendants(matching: .any)["mix-up-retry"].waitForExistence(timeout: 5))
        app.buttons["mix-up-reset"].tap()
        XCTAssertTrue(practice.waitForExistence(timeout: 5))
        practice.tap()
        submit("rooff", in: app)
        let advance = app.buttons["mix-up-advance"]
        XCTAssertTrue(advance.waitForExistence(timeout: 5))
        XCTAssertEqual(advance.label, "Edit Answer")
        XCTAssertFalse(app.descendants(matching: .any)["mix-up-correct"].exists)
        advance.tap()
        let draft = app.textFields["mix-up-answer"]
        XCTAssertTrue(draft.waitForExistence(timeout: 5))
        XCTAssertTrue(draft.label.contains("Kanji") && draft.label.contains("屋"))
        XCTAssertEqual(draft.value as? String, "rooff")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        app.typeText(XCUIKeyboardKey.delete.rawValue)
        XCTAssertEqual(draft.value as? String, "roof")
        app.keyboards.buttons["Go"].tap()
        let correct = app.descendants(matching: .any)["mix-up-correct"]
        XCTAssertTrue(correct.waitForExistence(timeout: 5))
        advance.tap()
        XCTAssertTrue(draft.waitForExistence(timeout: 5))
        XCTAssertTrue(draft.label.contains("Kanji") && draft.label.contains("部"))
        submit("part", in: app)
        XCTAssertTrue(correct.waitForExistence(timeout: 5))
        advance.tap()
        XCTAssertTrue(app.descendants(matching: .any)["mix-up-complete"].waitForExistence(timeout: 5))
        app.buttons["mix-up-done"].tap()

        XCTAssertTrue(incorrect.waitForExistence(timeout: 5))
        XCTAssertEqual(prompt.label, "部")
        XCTAssertEqual(app.staticTexts["extra-study-submitted-answer"].label, "Your answer: roof")
        XCTAssertEqual(app.staticTexts["extra-study-question-progress"].label, progress)
        app.buttons["extra-study-primary-action"].tap()
        submit("part", in: app, field: "extra-study-answer")
        XCTAssertTrue(app.staticTexts["extra-study-correct"].waitForExistence(timeout: 5))
        XCTAssertFalse(entry.exists)
    }

    private func submit(_ answer: String, in app: XCUIApplication, field: String = "mix-up-answer") {
        let input = app.textFields[field]
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        app.typeText(answer)
        XCTAssertEqual(input.value as? String, answer)
        app.keyboards.buttons["Go"].tap()
    }
}
