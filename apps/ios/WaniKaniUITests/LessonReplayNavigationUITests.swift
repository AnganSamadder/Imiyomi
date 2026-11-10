import XCTest

@MainActor
final class LessonReplayNavigationUITests: XCTestCase {
    private var application: XCUIApplication?
    private enum Entry { case today, extraStudy }

    override func setUpWithError() throws {
        continueAfterFailure = false
        executionTimeAllowance = 180
    }

    override func tearDownWithError() throws { application?.terminate() }

    func testTodayRecentMistakesReplayKeepsRelatedNavigationAndRestoresPosition() {
        exerciseReplay(entry: .today)
    }

    func testExtraStudyRedoLessonsKeepsRelatedNavigationAndRestoresPosition() {
        exerciseReplay(entry: .extraStudy)
    }

    private func exerciseReplay(entry: Entry) {
        let app = launchAccount()
        openReplay(entry, in: app, completePractice: entry == .extraStudy)
        assertSubject("1/3", in: app)
        checkCard("201", meaning: "One", in: app)
        app.buttons["lesson-next-subject-button"].tap()
        assertSubject("2/3", in: app)
        checkCard("202", meaning: "Tree", in: app)
        checkCard("102", meaning: "School", nestedID: "101", in: app)
        app.buttons["lesson-previous-subject-button"].tap()
        assertSubject("1/3", in: app)
        app.buttons["lesson-next-subject-button"].tap()
        assertSubject("2/3", in: app)
        dismissReplay(in: app)
        openReplay(entry, in: app)
        assertSubject("2/3", in: app)
        app.terminate()
        app.launch()
        openReplay(entry, in: app)
        assertSubject("2/3", in: app)
        app.buttons["lesson-next-subject-button"].tap()
        assertSubject("3/3", in: app)
        let finish = app.buttons["lesson-finish-content-replay-button"]
        XCTAssertTrue(finish.isHittable)
        XCTAssertLessThanOrEqual(finish.frame.maxY, app.frame.maxY)
        finish.tap()
        let returnToToday = app.buttons["lesson-replay-return-to-today"]
        reveal(returnToToday, in: app)
        returnToToday.tap()
        XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 5))
        openReplay(entry, in: app)
        assertSubject("1/3", in: app)
        dismissReplay(in: app)
    }

    private func launchAccount() -> XCUIApplication {
        let app = UITestApplicationFactory.make()
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated", "-FixtureAccountScenario", "activeMidLevel",
            "-FixtureLessonRelatedReplay", "-FixtureResetPersistentState"
        ]
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        application = app
        app.launch()
        app.launchArguments.removeAll { $0 == "-FixtureResetPersistentState" }
        XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 5))
        return app
    }

    private func openReplay(_ entry: Entry, in app: XCUIApplication, completePractice: Bool = false) {
        if entry == .today {
            let redo = app.buttons["dashboard-redo-recent-mistakes-lessons"]
            reveal(redo, in: app)
            redo.tap()
        } else {
            if !app.buttons["extra-study-redo-lessons"].exists {
                app.tabBars.buttons["Settings"].tap()
                if !app.buttons["extra-study-redo-lessons"].exists {
                    let tool = app.buttons["settings-extra-study"]
                    reveal(tool, in: app)
                    tool.tap()
                }
            }
            if completePractice { finishPractice(in: app) }
            let redo = app.buttons["extra-study-redo-lessons"]
            reveal(redo, in: app)
            redo.tap()
        }
        XCTAssertTrue(identity(in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["lesson-picker-button"].exists)
    }

    private func finishPractice(in app: XCUIApplication) {
        let mistakes = app.buttons["extra-study-recentMistakes"]
        reveal(mistakes, in: app)
        mistakes.tap()
        let answers = ["ground", "school", "kou", "school", "gakkou"]
        for answer in answers {
            let input = app.textFields["extra-study-answer"]
            XCTAssertTrue(input.waitForExistence(timeout: 5))
            let keyboard = app.keyboards.firstMatch
            XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
            let action = app.buttons["extra-study-primary-action"]
            let clear = XCTNSPredicateExpectation(
                predicate: NSPredicate { _, _ in
                    input.frame.maxY <= keyboard.frame.minY && action.frame.maxY <= keyboard.frame.minY
                }, object: nil
            )
            XCTAssertEqual(XCTWaiter.wait(for: [clear], timeout: 5), .completed)
            // The practice flow already focuses its input. Avoid a second caret
            // tap while its keyboard and scroll context are settling.
            app.typeText(answer)
            let expected = answer == "kou" ? "コウ" : answer == "gakkou" ? "がっこう" : answer
            XCTAssertEqual(input.value as? String, expected)
            XCTAssertTrue(action.isHittable)
            action.tap()
            XCTAssertTrue(app.staticTexts["extra-study-correct"].waitForExistence(timeout: 5))
            action.tap()
        }
        XCTAssertTrue(app.buttons["extra-study-redo-lessons"].waitForExistence(timeout: 5))
    }

    private func checkCard(_ id: String, meaning: String, nestedID: String? = nil, in app: XCUIApplication) {
        let card = app.buttons["lesson-related-subject-\(id)"]
        reveal(card, in: app)
        let originalY = card.frame.minY
        card.tap()
        assertDefinition(meaning, in: app)
        if let nestedID {
            let nested = app.buttons["subject-detail-components-\(nestedID)"]
            reveal(nested, in: app)
            nested.tap()
            assertDefinition("School", in: app)
            goBackFromDefinition(in: app)
            assertDefinition(meaning, in: app)
        }
        goBackFromDefinition(in: app)
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        XCTAssertTrue(card.isHittable)
        XCTAssertEqual(card.frame.minY, originalY, accuracy: 5, "Replay definition Back preserves its exact position")
        let capture = XCTAttachment(screenshot: app.screenshot())
        capture.name = "Replay related card \(id) after Back"
        capture.lifetime = .keepAlways
        add(capture)
    }

    private func goBackFromDefinition(in app: XCUIApplication) {
        let buttons = app.navigationBars.buttons.matching(identifier: "BackButton")
        guard let back = buttons.allElementsBoundByIndex.first(where: { $0.isHittable }) else {
            XCTFail("The visible definition must expose its native Back control.")
            return
        }
        back.tap()
    }

    private func assertDefinition(_ meaning: String, in app: XCUIApplication) {
        let detail = app.descendants(matching: .any).matching(identifier: "subject-detail-identity").firstMatch
        XCTAssertTrue(detail.waitForExistence(timeout: 5))
        XCTAssertTrue(detail.label.contains(meaning), detail.label)
        XCTAssertFalse(app.buttons["subject-detail-previous"].exists)
        XCTAssertFalse(app.buttons["subject-detail-next"].exists)
        XCTAssertFalse(app.buttons["lesson-next-subject-button"].exists)
    }

    private func identity(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "lesson-subject-identity").firstMatch
    }

    private func assertSubject(_ progress: String, in app: XCUIApplication) {
        let subject = identity(in: app)
        XCTAssertTrue(subject.waitForExistence(timeout: 5))
        XCTAssertTrue(subject.label.contains("Subject \(progress)"), subject.label)
    }

    private func dismissReplay(in app: XCUIApplication) {
        let heading = app.staticTexts["lesson-study-phase"]
        XCTAssertTrue(heading.isHittable)
        let start = app.coordinate(withNormalizedOffset: .zero).withOffset(
            CGVector(dx: app.frame.width / 2, dy: heading.frame.minY - app.frame.minY - 24)
        )
        start.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)))
        XCTAssertTrue(identity(in: app).waitForNonExistence(timeout: 5))
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        LessonUITestViewport.reveal(element, in: app)
    }
}
