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

    func test_darkFreshTenThenRemainingTwoReturnToToday() throws {
        try completeTwoBatches(appearance: .dark)
    }

    private func launchCanonicalAccount(appearance: UITestAppearance) throws -> XCUIApplication {
        let app = UITestApplicationFactory.make(authenticated: true, appearance: appearance)
        let runID = try XCTUnwrap(app.launchEnvironment["WANIKANI_UI_TEST_RUN_ID"])
        try require(!runID.isEmpty, "The factory must supply an isolated run ID.")
        // Canonical account admission accepts the explicit account auth selector,
        // whereas the factory's legacy -UITestingAuthenticated selects a probe.
        app.launchArguments.removeAll { $0 == "-UITestingAuthenticated" }
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated", "-FixtureAccountScenario", "activeMidLevel",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ]
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        let canonicalArguments = app.launchArguments
        try require(canonicalArguments.filter { $0.hasPrefix("-UITest") } == ["-UITesting"],
                    "Legacy scenario and authentication flags must not select the diagnostic queue.")
        try require(canonicalArguments.filter { $0.hasPrefix("-Fixture") }
                    == ["-FixtureAccount", "-FixtureAccountAuthenticated", "-FixtureAccountScenario"],
                    "Only ordinary account selectors may enter the canonical queue.")
        // Reset is handled by RootAppRuntime before composition, but the flag
        // excludes canonical queue admission. Never grade this reset-only launch.
        do {
            app.launchArguments.append("-FixtureResetPersistentState")
            app.launch()
            try waitFor(app.tabBars.buttons["Reviews"])
            app.terminate()
            app.launchArguments = canonicalArguments
            try require(app.launchEnvironment["WANIKANI_UI_TEST_RUN_ID"] == runID,
                        "Reset and canonical launch must retain the factory's run ID.")
            app.launch()
            try waitFor(app.tabBars.buttons["Reviews"])
            return app
        } catch {
            app.terminate()
            throw error
        }
    }

    private func completeTwoBatches(appearance: UITestAppearance) throws {
        let app = try launchCanonicalAccount(appearance: appearance)
        defer { app.terminate() }
        try openReviews(app)
        let original = try readPrompt(app, questionsLeft: 24)
        try preserveDraftWhileToggling(app, prompt: original)

        let first = try completeBatch(app, subjects: 10, initialQuestions: 24)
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

    private func preserveDraftWhileToggling(_ app: XCUIApplication, prompt: Prompt) throws {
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
            try require(try readPrompt(app, questionsLeft: 24) == prompt, "Toggling must preserve the exact prompt.")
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
        try require(try readPrompt(app, questionsLeft: 24) == prompt, "Clearing must leave the question ungraded.")
    }

    private func completeBatch(
        _ app: XCUIApplication, subjects: Int, initialQuestions: Int
    ) throws -> Set<String> {
        var answered: [String: Set<Question>] = [:]
        for index in 0..<(subjects * 2) {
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
            if index == subjects * 2 - 1 { try assertTodaySelected(app) }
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
        try require(element.waitForExistence(timeout: 5), "Expected journey control is missing.")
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
