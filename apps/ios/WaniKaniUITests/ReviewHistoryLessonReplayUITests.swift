import XCTest

@MainActor
final class ReviewHistoryLessonReplayUITests: FixtureUITestCase {
    private var application: XCUIApplication?

    override func setUpWithError() throws {
        try super.setUpWithError()
        continueAfterFailure = false
        executionTimeAllowance = 360
    }

    override func tearDownWithError() throws {
        application?.terminate()
        try super.tearDownWithError()
    }

    func testHistoryReplayPreservesWrongFeedbackAndUndoAtLargerText() {
        let app = launch(appearance: .dark, dedicated: false, largerText: true)
        let field = app.textFields["review-answer-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        let isMeaning = field.placeholderValue == "Enter meaning"
        let count = questionCount(in: app)
        enterAnswer(isMeaning ? "unrelated" : "hoka", in: app)
        let answer = isMeaning ? "unrelated" : "ほか"
        XCTAssertEqual(field.value as? String, answer)
        app.buttons["review-submit-button"].tap()
        let feedback = app.staticTexts["review-answer-result"]
        XCTAssertTrue(feedback.waitForExistence(timeout: 5))
        XCTAssertEqual(feedback.label, "Incorrect")
        let feedbackValue = feedback.value as? String
        let afterCount = questionCount(in: app)
        openHistory(in: app)
        checkHistoryNeighbors(in: app)
        openReplay(in: app)
        assertSubject("1/1", in: app)
        checkCard("302", meaning: "Part", nestedID: "301", in: app)
        finishReplay(in: app)
        doneReplay(in: app)
        app.buttons["review-history-done"].tap()
        XCTAssertEqual(feedback.label, "Incorrect")
        XCTAssertEqual(feedback.value as? String, feedbackValue)
        XCTAssertEqual(questionCount(in: app), afterCount)
        let undo = app.buttons["review-undo-button"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        XCTAssertTrue(undo.isHittable)
        undo.tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertFalse(feedback.exists)
        XCTAssertEqual(questionCount(in: app), count)
        let restored = field.value as? String ?? ""
        XCTAssertEqual(restored == field.placeholderValue ? "" : restored, "")
    }

    func testHistoryReplayKeepsDraftAndRestoresSubjectAcrossRelaunch() {
        let app = launch(appearance: .light, dedicated: true)
        gradeThreeUniqueSubjects(in: app)
        let field = app.textFields["review-answer-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        enterAnswer(field.placeholderValue == "Enter meaning" ? "unsubmitted draft" : "mitoukou", in: app)
        let draft = field.value as? String
        let prompt = app.staticTexts["app-screen-title"].label
        let count = questionCount(in: app)
        openHistory(in: app)
        openReplay(in: app)
        assertSubject("1/3", in: app)
        checkRetainedSubjects(in: app)
        app.buttons["lesson-previous-subject-button"].tap()
        assertSubject("2/3", in: app)
        doneReplay(in: app)
        closeHistoryAndCheckDraft(draft, prompt: prompt, count: count, in: app)
        openHistory(in: app)
        openReplay(in: app)
        assertSubject("2/3", in: app)
        doneReplay(in: app)
        app.buttons["review-history-done"].tap()
        app.activate()
        XCUIDevice.shared.press(.home)
        app.terminate()
        app.launch()
        app.tabBars.buttons["Reviews"].tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, draft)
        XCTAssertEqual(app.staticTexts["app-screen-title"].label, prompt)
        XCTAssertEqual(questionCount(in: app), count)
        openHistory(in: app)
        openReplay(in: app)
        assertSubject("2/3", in: app)
        app.buttons["lesson-next-subject-button"].tap()
        assertSubject("3/3", in: app)
        finishReplay(in: app)
        doneReplay(in: app)
        openReplay(in: app)
        assertSubject("1/3", in: app)
        doneReplay(in: app)
        closeHistoryAndCheckDraft(draft, prompt: prompt, count: count, in: app)
    }

    private func gradeThreeUniqueSubjects(in app: XCUIApplication) {
        var subjects: Set<String> = []
        let answers = ["部屋": ("room", "heya"), "部": ("part", "bu"),
                       "屋": ("roof", "oku"), "言": ("speech", "")]
        for _ in 0..<8 {
            let field = app.textFields["review-answer-field"]
            XCTAssertTrue(field.waitForExistence(timeout: 5))
            if subjects.count == 3 { break }
            let glyph = app.staticTexts["app-screen-title"].label
            guard let answer = answers[glyph] else { XCTFail("Unexpected fixture subject: \(glyph)"); return }
            enterAnswer(field.placeholderValue == "Enter meaning" ? answer.0 : answer.1, in: app)
            app.buttons["review-submit-button"].tap()
            let result = app.staticTexts["review-answer-result"]
            XCTAssertTrue(result.waitForExistence(timeout: 5))
            XCTAssertEqual(result.label, "Correct")
            subjects.insert(glyph)
            app.buttons["review-next-button"].tap()
        }
        XCTAssertEqual(subjects.count, 3)
        XCTAssertTrue(subjects.contains("部屋"), "The route must retain a real related-card subject")
    }

    private func checkRetainedSubjects(in app: XCUIApplication) {
        var sawRoom = false
        for index in 1...3 {
            assertSubject("\(index)/3", in: app)
            if identity(in: app).label.contains("部屋") {
                checkCard("302", meaning: "Part", nestedID: "301", in: app)
                sawRoom = true
            }
            if index < 3 { app.buttons["lesson-next-subject-button"].tap() }
        }
        XCTAssertTrue(sawRoom)
    }

    private func closeHistoryAndCheckDraft(
        _ draft: String?, prompt: String, count: String, in app: XCUIApplication
    ) {
        app.buttons["review-history-done"].tap()
        let field = app.textFields["review-answer-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, draft)
        XCTAssertEqual(app.staticTexts["app-screen-title"].label, prompt)
        XCTAssertEqual(questionCount(in: app), count)
        XCTAssertFalse(app.staticTexts["review-answer-result"].exists)
    }

    private func checkHistoryNeighbors(in app: XCUIApplication) {
        let row = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "review-history-item-52-"
        )).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        let details = app.descendants(matching: .any)
            .matching(identifier: "review-history-subject-details").firstMatch
        XCTAssertTrue(details.waitForExistence(timeout: 5))
        back(in: app)
        let saved = app.buttons["review-saved-work-button"]
        XCTAssertTrue(saved.isHittable)
        saved.tap()
        XCTAssertTrue(app.staticTexts["No archived review work."].waitForExistence(timeout: 5))
        app.navigationBars["Saved Work"].buttons["Done"].tap()
        XCTAssertTrue(app.buttons["review-history-redo-lessons"].waitForExistence(timeout: 5))
    }

    private func launch(appearance: UITestAppearance, dedicated: Bool, largerText: Bool = false) -> XCUIApplication {
        let app = UITestApplicationFactory.make(appearance: appearance)
        app.launchArguments += ["-FixtureAccount", "-FixtureAccountAuthenticated", "-FixtureResetPersistentState"]
        if dedicated {
            app.launchArguments += ["-FixtureAccountScenario", "activeMidLevel", "-FixtureHistoryLessonReplay"]
        } else {
            app.launchArguments += ["-UITestScenario", "reviewVocabulary", "-FixtureReviewSubjectNavigation"]
        }
        if largerText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"]
        }
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        application = app
        app.launch()
        app.launchArguments.removeAll { $0 == "-FixtureResetPersistentState" }
        XCTAssertTrue(app.tabBars.buttons["Reviews"].waitForExistence(timeout: 5))
        app.tabBars.buttons["Reviews"].tap()
        return app
    }

    private func enterAnswer(_ answer: String, in app: XCUIApplication) {
        let field = app.textFields["review-answer-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        let keyboard = app.keyboards.firstMatch
        if !keyboard.exists { field.tap() }
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        let submit = app.buttons["review-submit-button"]
        let clear = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in
                field.frame.maxY <= keyboard.frame.minY && submit.frame.maxY <= keyboard.frame.minY
            }, object: nil
        )
        XCTAssertEqual(XCTWaiter.wait(for: [clear], timeout: 5), .completed)
        app.typeText(answer)
    }

    private func questionCount(in app: XCUIApplication) -> String {
        app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "[0-9]+ questions? left")).firstMatch.label
    }

    private func openHistory(in app: XCUIApplication) {
        let history = app.buttons["review-last-answers-button"]
        XCTAssertTrue(history.waitForExistence(timeout: 5))
        history.tap()
        XCTAssertTrue(app.navigationBars["Last Answers"].waitForExistence(timeout: 5))
    }

    private func openReplay(in app: XCUIApplication) {
        let replay = app.buttons["review-history-redo-lessons"]
        XCTAssertTrue(replay.waitForExistence(timeout: 5))
        XCTAssertTrue(replay.isHittable)
        replay.tap()
        XCTAssertTrue(identity(in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["lesson-picker-button"].exists)
        XCTAssertTrue(app.buttons["review-history-replay-done"].isHittable)
    }

    private func identity(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "lesson-subject-identity").firstMatch
    }

    private func assertSubject(_ progress: String, in app: XCUIApplication) {
        let subject = identity(in: app)
        XCTAssertTrue(subject.waitForExistence(timeout: 5))
        XCTAssertTrue(subject.label.contains("Subject \(progress)"), subject.label)
    }

    private func checkCard(_ id: String, meaning: String, nestedID: String? = nil, in app: XCUIApplication) {
        let card = app.buttons["lesson-related-subject-\(id)"]
        LessonUITestViewport.reveal(card, in: app)
        let originalY = card.frame.minY
        card.tap()
        assertDefinition(meaning, in: app)
        if let nestedID {
            let nested = app.buttons["subject-detail-amalgamations-\(nestedID)"]
            LessonUITestViewport.reveal(nested, in: app)
            nested.tap()
            assertDefinition("Room", in: app)
            back(in: app)
            assertDefinition(meaning, in: app)
        }
        back(in: app)
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        XCTAssertTrue(card.isHittable)
        XCTAssertEqual(card.frame.minY, originalY, accuracy: 5)
    }

    private func assertDefinition(_ meaning: String, in app: XCUIApplication) {
        let detail = app.descendants(matching: .any).matching(identifier: "subject-detail-identity").firstMatch
        XCTAssertTrue(detail.waitForExistence(timeout: 5))
        XCTAssertTrue(detail.label.contains(meaning), detail.label)
        XCTAssertFalse(app.buttons["subject-detail-next"].exists)
        XCTAssertFalse(app.buttons["subject-detail-previous"].exists)
    }

    private func back(in app: XCUIApplication) {
        guard let back = app.navigationBars.buttons.matching(identifier: "BackButton")
            .allElementsBoundByIndex.first(where: { $0.isHittable }) else {
            XCTFail("Visible definition needs native Back")
            return
        }
        back.tap()
    }

    private func finishReplay(in app: XCUIApplication) {
        let finish = app.buttons["lesson-finish-content-replay-button"]
        XCTAssertTrue(finish.isHittable)
        finish.tap()
        XCTAssertTrue(app.staticTexts["Redo Lessons complete"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["lesson-replay-return-to-today"].exists)
    }

    private func doneReplay(in app: XCUIApplication) {
        app.buttons["review-history-replay-done"].tap()
        XCTAssertTrue(app.buttons["review-history-redo-lessons"].waitForExistence(timeout: 5))
        XCTAssertFalse(identity(in: app).exists)
    }
}
