import XCTest

@MainActor
final class ExtraStudyMixUpUITests: XCTestCase {
    private func openRecentMistakes(in app: XCUIApplication) {
        continueAfterFailure = false
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated", "-FixtureAccountScenario", "activeMidLevel",
            "-FixtureResetPersistentState"
        ]
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launchEnvironment["IMIYOMI_EPHEMERAL_FIXTURE"] = "1"
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 5))
        let mistakes = app.buttons["dashboard-extra-study-recentMistakes"]
        LessonUITestViewport.reveal(mistakes, in: app)
        mistakes.tap()

        let prompt = app.descendants(matching: .any)["extra-study-prompt"]
        XCTAssertTrue(prompt.waitForExistence(timeout: 5))
        XCTAssertEqual(prompt.label, "部")
    }

    func testWrongMeaningOpensPrivatePairAndReturnsToOriginalRetry() throws {
        let app = UITestApplicationFactory.make()
        defer { app.terminate() }
        openRecentMistakes(in: app)
        let prompt = app.descendants(matching: .any)["extra-study-prompt"]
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
        let check = app.buttons["mix-up-check"]
        XCTAssertTrue(check.waitForExistence(timeout: 5))
        XCTAssertFalse(check.isEnabled)
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        try app.performAccessibilityAudit(for: [.contrast, .textClipped])

        submit("part", in: app)
        XCTAssertTrue(app.descendants(matching: .any)["mix-up-retry"].waitForExistence(timeout: 5))
        let reset = app.buttons["mix-up-reset"]
        XCTAssertTrue(reset.isHittable)
        let leadingEdge = reset.frame.minX
        reset.tap()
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
        draft.typeText("\n")
        let correct = app.descendants(matching: .any)["mix-up-correct"]
        XCTAssertTrue(correct.waitForExistence(timeout: 5))
        advance.tap()
        XCTAssertTrue(draft.waitForExistence(timeout: 5))
        XCTAssertTrue(draft.label.contains("Kanji") && draft.label.contains("部"))
        submit("part", in: app)
        XCTAssertTrue(correct.waitForExistence(timeout: 5))
        advance.tap()
        XCTAssertTrue(app.descendants(matching: .any)["mix-up-complete"].waitForExistence(timeout: 5))
        XCTAssertTrue(reset.waitForExistence(timeout: 5))
        XCTAssertEqual(reset.label, "Compare Again")
        XCTAssertEqual(reset.frame.minX, leadingEdge, accuracy: 1, "Completion should retain the quiz margins")
        try app.performAccessibilityAudit(for: [.contrast, .textClipped])
        let close = app.buttons["mix-up-done"]
        XCTAssertEqual(close.label, "Done")
        close.tap()

        XCTAssertTrue(incorrect.waitForExistence(timeout: 5))
        XCTAssertEqual(prompt.label, "部")
        XCTAssertEqual(app.staticTexts["extra-study-submitted-answer"].label, "Your answer: roof")
        XCTAssertEqual(app.staticTexts["extra-study-question-progress"].label, progress)
        app.buttons["extra-study-primary-action"].tap()
        submit("part", in: app, field: "extra-study-answer")
        XCTAssertTrue(app.staticTexts["extra-study-correct"].waitForExistence(timeout: 5))
        XCTAssertFalse(entry.exists)
    }

    func testReadingPairFinalizesGradedKanaAndKeepsGuidedDraftEditable() {
        let app = UITestApplicationFactory.make()
        defer { app.terminate() }
        openRecentMistakes(in: app)
        submit("part", in: app, field: "extra-study-answer")
        XCTAssertTrue(app.staticTexts["extra-study-correct"].waitForExistence(timeout: 5))
        app.buttons["extra-study-primary-action"].tap()
        submit("oku", in: app, field: "extra-study-answer", expectedDraft: "オク")
        XCTAssertTrue(app.staticTexts["extra-study-incorrect"].waitForExistence(timeout: 5))
        let entry = app.buttons["extra-study-mix-up"]
        LessonUITestViewport.reveal(entry, in: app)
        entry.tap()
        let practice = app.buttons["mix-up-practice-11"]
        XCTAssertTrue(practice.waitForExistence(timeout: 5))
        practice.tap()

        submit("san", in: app, expectedDraft: "サn")
        let submitted = app.staticTexts["mix-up-submitted-answer"]
        XCTAssertTrue(submitted.waitForExistence(timeout: 5))
        XCTAssertEqual(submitted.label, "Your answer: サン")
        let advance = app.buttons["mix-up-advance"]
        XCTAssertEqual(advance.label, "Try Again")
        advance.tap()
        submit("1san", in: app, expectedDraft: "1サn")
        XCTAssertTrue(submitted.waitForExistence(timeout: 5))
        XCTAssertEqual(submitted.label, "Your answer: 1サn")
        XCTAssertEqual(advance.label, "Edit Answer")
        advance.tap()
        let draft = app.textFields["mix-up-answer"]
        XCTAssertTrue(draft.waitForExistence(timeout: 5))
        XCTAssertEqual(draft.value as? String, "1サn")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        app.typeText("a")
        XCTAssertEqual(draft.value as? String, "1サナ")
    }

    func testOnlyANewGradedMistakeShowsTheSessionRepeatLabel() {
        let app = UITestApplicationFactory.make()
        defer { app.terminate() }
        openRecentMistakes(in: app)
        let entry = app.buttons["extra-study-mix-up"]
        let practice = app.buttons["mix-up-practice-11"]
        let repeated = app.descendants(matching: .any)["mix-up-repeat-11"]
        let incorrect = app.staticTexts["extra-study-incorrect"]
        func openComparison() {
            XCTAssertTrue(incorrect.waitForExistence(timeout: 5))
            LessonUITestViewport.reveal(entry, in: app)
            entry.tap()
            XCTAssertTrue(practice.waitForExistence(timeout: 5))
        }

        submit("roof", in: app, field: "extra-study-answer")
        for _ in 0..<2 {
            openComparison()
            XCTAssertFalse(repeated.exists)
            app.buttons["mix-up-done"].tap()
        }
        XCTAssertTrue(incorrect.waitForExistence(timeout: 5))
        app.buttons["extra-study-primary-action"].tap()
        submit("roof", in: app, field: "extra-study-answer")
        openComparison()
        XCTAssertTrue(repeated.waitForExistence(timeout: 5))
        XCTAssertEqual(repeated.label, "2 confirmed mix-ups this session")
        practice.tap()
        XCTAssertTrue(app.textFields["mix-up-answer"].waitForExistence(timeout: 5))
    }

    private func submit(
        _ answer: String, in app: XCUIApplication, field: String = "mix-up-answer", expectedDraft: String? = nil
    ) {
        let input = app.textFields[field]
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        app.typeText(answer)
        XCTAssertEqual(input.value as? String, expectedDraft ?? answer)
        if field == "extra-study-answer" {
            let submit = app.buttons["extra-study-primary-action"]
            UITestNativeControl.waitForSubmit(submit, above: app.keyboards.firstMatch)
            submit.tap()
        } else {
            // Use the focused field’s return action. A transitioning keyboard may
            // expose a second, offscreen Go key to the accessibility hierarchy.
            input.typeText("\n")
        }
    }
}
