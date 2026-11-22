import XCTest

@MainActor
final class ReviewWrapUpJourneyUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        executionTimeAllowance = 240
    }

    func test_lightFreshTenThenRemainingTwoReturnToToday() throws {
        try completeTwoBatches(appearance: .light)
    }

    func test_darkStartedReviewIncludedInTenThenRemainingTwoReturnToToday() throws {
        try completeTwoBatches(appearance: .dark, startsWithHalfReview: true)
    }

    private func launchCanonicalAccount(
        appearance: UITestAppearance, extraArguments: [String] = []
    ) throws -> XCUIApplication {
        let app = UITestApplicationFactory.make(authenticated: true, appearance: appearance)
        let runID = try XCTUnwrap(app.launchEnvironment["WANIKANI_UI_TEST_RUN_ID"])
        try require(!runID.isEmpty, "The factory must supply an isolated run ID.")
        // Canonical account admission accepts the explicit account auth selector,
        // whereas the factory's legacy -UITestingAuthenticated selects a probe.
        app.launchArguments.removeAll { $0 == "-UITestingAuthenticated" }
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated", "-FixtureAccountScenario", "activeMidLevel",
            "-FixtureResetPersistentState",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ]
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launchArguments += extraArguments
        let canonicalArguments = app.launchArguments
        try require(canonicalArguments.filter { $0.hasPrefix("-UITest") } == ["-UITesting"],
                    "Legacy scenario and authentication flags must not select the diagnostic queue.")
        try require(canonicalArguments.filter { $0.hasPrefix("-Fixture") }
                    == ["-FixtureAccount", "-FixtureAccountAuthenticated", "-FixtureAccountScenario",
                        "-FixtureResetPersistentState"],
                    "Only ordinary account selectors may enter the canonical queue.")
        // Reset precedes canonical admission in this launch. A separate diagnostic
        // reset launch would leave metadata that correctly prevents later admission.
        do {
            try require(app.launchEnvironment["WANIKANI_UI_TEST_RUN_ID"] == runID,
                        "Canonical launch must retain the factory's run ID.")
            app.launch()
            try waitFor(app.tabBars.buttons["Reviews"])
            return app
        } catch {
            app.terminate()
            throw error
        }
    }

    private func completeTwoBatches(appearance: UITestAppearance, startsWithHalfReview: Bool = false) throws {
        let app = try launchCanonicalAccount(appearance: appearance)
        defer { app.terminate() }
        try openReviews(app)
        var initialAnswered: [String: Set<Question>] = [:]
        let questionsLeft = startsWithHalfReview ? 23 : 24
        if startsWithHalfReview {
            let first = try readPrompt(app, questionsLeft: 24)
            try answerCorrectly(app, prompt: first, questionsLeftAfter: 23)
            initialAnswered[first.glyph] = [first.question]
            app.buttons["review-next-button"].tap()
        }
        let original = try readPrompt(app, questionsLeft: questionsLeft)
        try preserveDraftWhileToggling(app, prompt: original, questionsLeft: questionsLeft)

        let first = try completeBatch(
            app, subjects: 10, initialQuestions: questionsLeft, initialAnswered: initialAnswered
        )
        try require(first.count == 10, "The first batch must finish ten distinct subjects, both sides each.")
        try assertTodaySelected(app)

        // Keep this process and Reviews view model alive: its navigation signal
        // must be consumed so the second batch can issue the same Today request.
        try openReviews(app)
        _ = try readPrompt(app, questionsLeft: 4)
        let wrapUp = app.buttons["review-wrap-up-button"]
        try require(wrapUp.value as? String == "Off", "The new batch must start with Wrap Up off.")
        wrapUp.tap()
        try require(wrapUp.value as? String == "2 reviews remaining", "Two whole subjects must remain.")
        let second = try completeBatch(app, subjects: 2, initialQuestions: 4)
        try require(first.isDisjoint(with: second), "The second batch must contain only the two untouched subjects.")
        try require(first.union(second) == Set(Self.answers.keys), "All twelve fixture subjects must finish.")
        try assertTodaySelected(app)
        try require(!app.staticTexts["External network requests are disabled for UI tests"].exists,
                    "The journey must use fixture transport.")
    }

    private func preserveDraftWhileToggling(_ app: XCUIApplication, prompt: Prompt, questionsLeft: Int) throws {
        let field = app.textFields["review-answer-field"]
        field.tap()
        try waitFor(app.keyboards.firstMatch)
        field.typeText("pa")
        let draft = prompt.question == .meaning ? "pa" : "パ"
        try require(field.value as? String == draft, "The partial answer must be visible before toggling.")
        let wrapUp = app.buttons["review-wrap-up-button"]
        try waitFor(wrapUp)
        try require(wrapUp.label == "Wrap Up" && wrapUp.value as? String == "Off", "Wrap Up must start off.")
        for enabled in [true, false, true] {
            wrapUp.tap()
            try require(wrapUp.label == (enabled ? "Cancel Wrap Up" : "Wrap Up"), "Toggle label must match.")
            try require(wrapUp.value as? String == (enabled ? "10 reviews remaining" : "Off"),
                        "Toggling before grading must select ten full subjects.")
            try require(try readPrompt(app, questionsLeft: questionsLeft) == prompt,
                        "Toggling must preserve the exact prompt.")
            try require(field.value as? String == draft, "Toggling must preserve the exact partial answer.")
        }
        // The draft is one word in either script. Select it, use Select All if
        // offered, then delete through the keyboard rather than replacing state.
        field.doubleTap()
        let selectAll = app.menuItems["Select All"].firstMatch
        if selectAll.waitForExistence(timeout: 1) {
            selectAll.tap()
        } else if app.buttons["Select All"].exists {
            app.buttons["Select All"].tap()
        }
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: draft.count))
        let emptyValue = field.value as? String
        let placeholder = prompt.question == .meaning ? "Enter meaning" : "Enter reading"
        try require(emptyValue == "" || emptyValue == placeholder, "The partial answer must be fully cleared.")
        try require(try readPrompt(app, questionsLeft: questionsLeft) == prompt,
                    "Clearing must leave the question ungraded.")
    }

    private func completeBatch(
        _ app: XCUIApplication, subjects: Int, initialQuestions: Int,
        initialAnswered: [String: Set<Question>] = [:]
    ) throws -> Set<String> {
        var answered = initialAnswered
        let questionCount = subjects * 2 - initialAnswered.values.reduce(0) { $0 + $1.count }
        for index in 0..<questionCount {
            let prompt = try readPrompt(app, questionsLeft: initialQuestions - index)
            try require(answered[prompt.glyph]?.contains(prompt.question) != true, "A correct side must not repeat.")
            let completedBefore = answered.values.filter { $0 == Set(Question.allCases) }.count
            let remaining = subjects - completedBefore
            let noun = remaining == 1 ? "review" : "reviews"
            try require(app.buttons["review-wrap-up-button"].value as? String == "\(remaining) \(noun) remaining",
                        "Wrap Up must count subjects, including unfinished paired sides.")
            try answerCorrectly(app, prompt: prompt, questionsLeftAfter: initialQuestions - index - 1)
            answered[prompt.glyph, default: []].insert(prompt.question)
            try require(answered.count <= subjects, "A batch must not start an extra subject.")
            let next = app.buttons["review-next-button"]
            try waitFor(next)
            try require(next.isEnabled && next.isHittable, "Next must be actionable after correct feedback.")
            next.tap()
            if index == questionCount - 1 { try assertTodaySelected(app) }
        }
        try require(answered.count == subjects && answered.values.allSatisfy { $0 == Set(Question.allCases) },
                    "Every subject in this batch must finish both Meaning and Reading.")
        return Set(answered.keys)
    }

    private func answerCorrectly(_ app: XCUIApplication, prompt: Prompt, questionsLeftAfter: Int) throws {
        let answers = try XCTUnwrap(Self.answers[prompt.glyph])
        let field = app.textFields["review-answer-field"]
        field.tap()
        try waitFor(app.keyboards.firstMatch)
        field.typeText(prompt.question == .meaning ? answers.meaning : answers.romaji)
        let expected = prompt.question == .meaning ? answers.meaning : answers.katakana
        try require(field.value as? String == expected, "The keyboard must enter the accepted answer for \(prompt).")
        let key = app.keyboards.buttons[prompt.question == .meaning ? "Return" : "Go"]
        try waitFor(key)
        key.tap()
        let result = app.descendants(matching: .any)["review-answer-result"]
        try waitFor(result)
        try require(result.label == "Correct", "The fixture answer must grade correctly for \(prompt).")
        try require(result.value as? String == "Your answer: \(expected)", "Feedback must retain the typed answer.")
        try require(app.staticTexts[prompt.glyph].exists && app.staticTexts[prompt.question.rawValue].exists,
                    "Correct feedback must retain the exact glyph and question family.")
        try waitFor(app.staticTexts[questionCount(questionsLeftAfter)])
    }

    private func readPrompt(_ app: XCUIApplication, questionsLeft: Int) throws -> Prompt {
        try waitFor(app.textFields["review-answer-field"])
        try waitFor(app.staticTexts[questionCount(questionsLeft)])
        let glyphs = app.staticTexts.matching(NSPredicate(format: "label IN %@", Array(Self.answers.keys)))
        try require(glyphs.count == 1, "Expected exactly one known fixture glyph in the answering prompt.")
        let questions = app.staticTexts.matching(
            NSPredicate(format: "label IN %@", Question.allCases.map(\.rawValue))
        )
        try require(questions.count == 1, "Expected exactly one Kanji Meaning or Kanji Reading prompt.")
        let question = try XCTUnwrap(Question(rawValue: questions.element(boundBy: 0).label))
        return Prompt(glyph: glyphs.element(boundBy: 0).label, question: question)
    }

    private func openReviews(_ app: XCUIApplication) throws {
        let reviews = app.tabBars.buttons["Reviews"]
        try waitFor(reviews)
        reviews.tap()
        try waitFor(app.textFields["review-answer-field"])
        try require(reviews.isSelected, "The Reviews tab must be selected.")
    }

    private func assertTodaySelected(_ app: XCUIApplication) throws {
        let today = app.tabBars.buttons["Today"]
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "selected == true"), object: today)
        try require(XCTWaiter.wait(for: [selected], timeout: 5) == .completed,
                    "Next at the whole-subject boundary must navigate to Today.")
    }

    private func questionCount(_ count: Int) -> String {
        "\(count) \(count == 1 ? "question" : "questions") left"
    }

    private func waitFor(_ element: XCUIElement) throws {
        try require(element.exists || element.waitForExistence(timeout: 5), "Expected journey control is missing.")
    }

    private func tapWrapUpAndWait(_ button: XCUIElement, value: String) throws {
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            button.isEnabled && button.isHittable
        }, object: nil)
        try require(XCTWaiter.wait(for: [ready], timeout: 5) == .completed, "Wrap Up must be ready before tapping.")
        button.tap()
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", value), object: button)
        try require(XCTWaiter.wait(for: [changed], timeout: 5) == .completed,
                    "Expected Wrap Up to report \(value), saw \(String(describing: button.value)).")
    }

    private func require(_ condition: @autoclosure () throws -> Bool, _ message: String) throws {
        guard try condition() else {
            XCTFail(message)
            throw JourneyFailure.expectationFailed
        }
    }

    private enum JourneyFailure: Error { case expectationFailed }
    private enum Question: String, CaseIterable, Hashable {
        case meaning = "Kanji Meaning"
        case reading = "Kanji Reading"
    }
    private struct Prompt: Equatable {
        let glyph: String
        let question: Question
    }
    private struct Answers {
        let meaning: String
        let romaji: String
        let katakana: String
    }

    // AppContainer.activeAccountReviewEntries templates 302, 303, 313, 316–319,
    // then denseLessonRelatedSubjects 205–207, 215–216. All are accepted on'yomi.
    private static let answers: [String: Answers] = [
        "部": Answers(meaning: "Part", romaji: "bu", katakana: "ブ"),
        "屋": Answers(meaning: "Roof", romaji: "oku", katakana: "オク"),
        "都": Answers(meaning: "Metropolis", romaji: "to", katakana: "ト"),
        "写": Answers(meaning: "Copy", romaji: "sha", katakana: "シャ"),
        "考": Answers(meaning: "Think", romaji: "kou", katakana: "コウ"),
        "与": Answers(meaning: "Give", romaji: "yo", katakana: "ヨ"),
        "拷": Answers(meaning: "Torture", romaji: "gou", katakana: "ゴウ"),
        "二": Answers(meaning: "Two", romaji: "ni", katakana: "ニ"),
        "上": Answers(meaning: "Above", romaji: "jou", katakana: "ジョウ"),
        "下": Answers(meaning: "Below", romaji: "ka", katakana: "カ"),
        "義": Answers(meaning: "Righteousness", romaji: "gi", katakana: "ギ"),
        "務": Answers(meaning: "Task", romaji: "mu", katakana: "ム")
    ]
}

extension ReviewWrapUpJourneyUITests {
    func test_largestTextQuestionCountFlowsBelowSubjectAndPreservesReview() throws {
        let app = try launchCanonicalAccount(appearance: .dark, extraArguments: [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ])
        defer { app.terminate() }
        try openReviews(app)
        let original = try readPrompt(app, questionsLeft: 24)
        let count = app.staticTexts[questionCount(24)]
        let heading = app.staticTexts["app-screen-title"]
        try waitFor(heading)
        try require(count.frame.minY >= heading.frame.maxY,
                    "Accessibility question counts must flow below the subject rather than share its clipped badge.")
        try require(count.frame.width <= app.frame.width - 32,
                    "The count must wrap within the screen margins.")
        let field = app.textFields["review-answer-field"]
        field.tap()
        try waitFor(app.keyboards.firstMatch)
        field.typeText(original.question == .meaning ? "unrelated" : "hoka")
        let draft = field.value as? String
        app.buttons["review-last-answers-button"].tap()
        try waitFor(app.navigationBars["Last Answers"])
        app.buttons["review-history-done"].tap()
        try require(field.value as? String == draft, "History must preserve the unsubmitted answer.")
        try require(try readPrompt(app, questionsLeft: 24) == original,
                    "History must retain the same count and prompt.")
        app.buttons["review-submit-button"].tap()
        let result = app.descendants(matching: .any)["review-answer-result"]
        try waitFor(result)
        try require(result.label == "Incorrect", "The synthetic answer must grade as incorrect.")
        let undo = app.buttons["review-undo-button"]
        try waitFor(undo)
        undo.tap()
        try require(try readPrompt(app, questionsLeft: 24) == original,
                    "Undo must restore the prompt and full question count.")
        let empty = field.value as? String
        try require(empty == "" || empty == field.placeholderValue, "Undo must restore the empty answer field.")
    }

    func test_iconActionsPreserveDraftAndWrapUpAcrossHistoryAndRelaunch() throws {
        let app = try launchCanonicalAccount(appearance: .light)
        defer { app.terminate() }
        try openReviews(app)
        let original = try readPrompt(app, questionsLeft: 24)
        let field = app.textFields["review-answer-field"]
        field.tap()
        try waitFor(app.keyboards.firstMatch)
        field.typeText("pa")
        let draft = original.question == .meaning ? "pa" : "パ"
        let wrapUp = app.buttons["review-wrap-up-button"]
        let history = app.buttons["review-last-answers-button"]
        try require(wrapUp.label == "Wrap Up" && history.label == "Last Answers",
                    "Both actions must retain their accessible names.")
        let labels = XCTAttachment(screenshot: app.screenshot())
        labels.name = "Original Review icons - normal text"
        labels.lifetime = .keepAlways
        add(labels)
        try tapWrapUpAndWait(wrapUp, value: "10 reviews remaining")
        try require(wrapUp.isHittable && history.isHittable,
                    "The restored icon/count controls must remain reachable.")
        try require(app.frame.contains(wrapUp.frame) && app.frame.contains(history.frame),
                    "Both compact toolbar actions must fit within the screen.")
        try require(!wrapUp.frame.intersects(history.frame), "Toolbar actions must not overlap.")
        try require(try readPrompt(app, questionsLeft: 24) == original, "Wrap Up must retain the exact prompt.")
        try require(field.value as? String == draft, "Wrap Up must retain the typed draft.")
        try require(!app.buttons["review-wrap-up-help"].exists, "The added Wrap Up help row was removed.")
        history.tap()
        try waitFor(app.navigationBars["Last Answers"])
        try require(app.staticTexts["No attempts yet."].exists, "A draft must not become a graded answer.")
        app.buttons["review-history-done"].tap()
        try require(field.value as? String == draft, "History must preserve the draft.")
        XCUIDevice.shared.press(.home)
        app.terminate()
        app.launchArguments.removeAll { $0 == "-FixtureResetPersistentState" }
        app.launch()
        try openReviews(app)
        try require(try readPrompt(app, questionsLeft: 24) == original, "Relaunch must retain the prompt.")
        try require(field.value as? String == draft, "Relaunch must restore the exact draft.")
        try require(wrapUp.value as? String == "10 reviews remaining", "Relaunch must restore the same batch.")
        try tapWrapUpAndWait(wrapUp, value: "Off")
        try require(field.value as? String == draft, "Cancel must not clear the draft.")
    }

    func test_accessibilityActionsPreserveWrongFeedbackAndUndo() throws {
        let app = try launchCanonicalAccount(appearance: .dark, extraArguments: [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"
        ])
        defer { app.terminate() }
        try openReviews(app)
        let original = try readPrompt(app, questionsLeft: 24)
        let field = app.textFields["review-answer-field"]
        field.tap()
        try waitFor(app.keyboards.firstMatch)
        field.typeText(original.question == .meaning ? "unrelated" : "hoka")
        app.buttons["review-submit-button"].tap()
        let result = app.descendants(matching: .any)["review-answer-result"]
        try waitFor(result)
        try require(result.label == "Incorrect", "The synthetic answer must produce wrong feedback.")
        let wrapUp = app.buttons["review-wrap-up-button"]
        let history = app.buttons["review-last-answers-button"]
        try require(wrapUp.isHittable && history.isHittable, "Both actions must remain reachable at larger text.")
        wrapUp.tap()
        try require(wrapUp.value as? String == "10 reviews remaining",
                    "Started work must be included in a ten-subject batch.")
        try require(result.label == "Incorrect", "Toggling must retain feedback.")
        try require(!app.buttons["review-wrap-up-help"].exists, "The added Wrap Up help row was removed.")
        history.tap()
        try waitFor(app.navigationBars["Last Answers"])
        app.buttons["review-history-done"].tap()
        try require(result.label == "Incorrect", "History must return to wrong feedback.")
        wrapUp.tap()
        try require(wrapUp.value as? String == "Off", "Cancel must remain available with wrong feedback.")
        let undo = app.buttons["review-undo-button"]
        try waitFor(undo)
        undo.tap()
        try require(try readPrompt(app, questionsLeft: 24) == original, "Undo must restore the exact prompt.")
        let empty = field.value as? String
        try require(empty == "" || empty == field.placeholderValue,
                    "Undo must clear the answer field for a fresh answer, as before.")
    }
}
