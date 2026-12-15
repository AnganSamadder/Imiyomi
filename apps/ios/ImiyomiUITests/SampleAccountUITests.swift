import XCTest

@MainActor
final class SampleAccountUITests: XCTestCase {
    private var application: XCUIApplication?

    override func setUpWithError() throws {
        continueAfterFailure = false
        executionTimeAllowance = 180
    }

    override func tearDownWithError() throws { application?.terminate() }

    func testWelcomeReviewRefreshesTodayAndExitResetsTheAccount() throws {
        let app = openSample(from: "onboarding")
        tap(app.buttons["sample-account-guide"], in: app)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'やま'")).firstMatch
            .waitForExistence(timeout: 5))
        try app.performAccessibilityAudit(for: [.contrast, .hitRegion, .sufficientElementDescription, .textClipped])
        tap(app.buttons["sample-account-guide-done"], in: app)
        expectCount(1, for: "Reviews", in: app)
        tap(app.tabBars.buttons["Reviews"], in: app)
        for (question, answer) in [("Meaning", "mountain"), ("Reading", "yama")] {
            XCTAssertTrue(app.staticTexts["Vocabulary \(question)"].waitForExistence(timeout: 5))
            submit(answer, prefix: "review", in: app)
            let result = app.descendants(matching: .any)["review-answer-result"].firstMatch
            expectLabel("Correct", on: result)
            let next = app.buttons["review-next-button"]
            expectLabel("Continue sample", on: next)
            XCTAssertFalse(app.buttons["Send to WaniKani"].exists)
            tap(next, in: app)
        }
        XCTAssertTrue(app.staticTexts["Review session complete"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["These results reset when you exit the sample."].exists)
        XCTAssertFalse(app.tabBars.firstMatch.exists)
        tap(app.buttons["review-completion-today-button"], in: app)
        expectCount(0, for: "Reviews", in: app)
        XCTAssertTrue(app.tabBars.buttons["Today"].isSelected)
        exitSample(in: app)
        tap(app.buttons["sample-account-open"], in: app)
        expectCount(1, for: "Reviews", in: app)
        exitSample(in: app)
        tap(app.buttons["sample-done"], in: app)
        XCTAssertTrue(app.buttons["onboarding-connect-account"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.tabBars.buttons["Today"].exists)
    }

    func testLoginSampleCompletesLessonWithoutAccountAccess() {
        let app = openSample(from: "signedOut", appearance: .dark)
        expectCount(1, for: "Today’s Lessons", in: app)
        tap(app.scrollViews.buttons["Today’s Lessons"], in: app)
        let subject = app.descendants(matching: .any)["lesson-subject-identity"].firstMatch
        XCTAssertTrue(subject.waitForExistence(timeout: 5))
        XCTAssertTrue(subject.label.contains("川"))
        XCTAssertFalse(app.buttons["lesson-next-subject-button"].exists)
        for (jump, section) in [("reading", "lesson-readings-section"), ("context", "lesson-context-section")] {
            let link = app.buttons["lesson-study-section-\(jump)"]
            LessonUITestViewport.reveal(link, in: app)
            link.tap()
            XCTAssertTrue(app.staticTexts[section].waitForExistence(timeout: 5))
            LessonUITestViewport.reveal(app.staticTexts[section], in: app)
        }
        tap(app.buttons["lesson-start-quiz-button"], in: app)
        for (question, answer) in [("Meaning", "river"), ("Reading", "kawa")] {
            expectLabel(question, on: app.staticTexts["lesson-question-label"])
            submit(answer, prefix: "lesson", in: app)
            let feedback = app.descendants(matching: .any)["lesson-quiz-feedback"].firstMatch
            let detail = question == "Meaning" ? "Your answer was accepted." : "Continue finishes this sample lesson."
            expectLabel("Correct. \(detail)", on: feedback)
            let next = app.buttons["lesson-submit-button"]
            expectLabel("Continue", on: next)
            tap(next, in: app)
        }
        XCTAssertTrue(app.staticTexts["Lesson session complete"].waitForExistence(timeout: 5))
        tap(app.tabBars.buttons["Today"], in: app)
        expectCount(0, for: "Today’s Lessons", in: app)
        exitSample(in: app)
        tap(app.buttons["sample-done"], in: app)
        XCTAssertTrue(app.secureTextFields["wanikani-api-token-field"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.tabBars.buttons["Today"].exists)
    }

    func testStudyPreferenceBeforeFirstReviewAffectsOnlyThisVisit() {
        let app = openSample(from: "onboarding")
        tap(app.tabBars.buttons["Settings"], in: app)
        tap(app.buttons["settings-study"], in: app)
        let undo = app.switches["settings-undo-button"]
        reveal(undo, in: app)
        XCTAssertEqual(undo.value as? String, "1")
        UITestNativeControl.toggle(undo)
        let saved = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == '0' AND enabled == true"), object: undo
        )
        XCTAssertEqual(XCTWaiter.wait(for: [saved], timeout: 5), .completed)
        for allowUndo in [false, true] {
            tap(app.tabBars.buttons["Reviews"], in: app)
            XCTAssertTrue(app.staticTexts["Vocabulary Meaning"].waitForExistence(timeout: 5))
            submit("ocean", prefix: "review", in: app)
            XCTAssertTrue(app.buttons["review-next-button"].waitForExistence(timeout: 5))
            XCTAssertEqual(app.buttons["review-undo-button"].exists, allowUndo)
            if allowUndo { tap(app.buttons["review-undo-button"], in: app) }
            exitSample(in: app)
            if !allowUndo { tap(app.buttons["sample-account-open"], in: app) }
        }
    }

    func testTodaySampleDiscussionStaysInsideTheSample() {
        let app = openSample(from: "onboarding")
        let discussion = app.buttons["dashboard-sample-community"]
        tap(discussion, in: app)
        XCTAssertTrue(app.staticTexts["Example discussion"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["community-topic--1"].exists)
        XCTAssertFalse(app.buttons["external-handoff-community"].exists)
        XCTAssertFalse(app.alerts["Open Official WaniKani Site?"].exists)
        tap(app.buttons["presented-route-dismiss"], in: app)
        XCTAssertTrue(app.tabBars.buttons["Today"].isSelected)
        exitSample(in: app)
    }

    func testLocalSearchAndCommunityExamples() {
        let app = openSample(from: "signedOut")
        tap(app.buttons["today-tool-search"], in: app)
        let field = app.textFields["subject-search-field"]
        tap(field, in: app)
        field.typeText("mountain")
        XCTAssertEqual(field.value as? String, "mountain")
        // A hardware keyboard can leave a non-hittable Search key in the accessibility tree.
        let key = app.keyboards.buttons["Search"]
        // The query can land before the keyboard finishes appearing over the in-page button.
        if key.waitForExistence(timeout: 3), key.wait(for: \.isHittable, toEqual: true, timeout: 5) {
            XCTAssertTrue(key.isEnabled)
            key.tap()
        } else {
            tap(app.buttons["subject-search-submit"], in: app)
        }
        expectLabel("1 result found for mountain", on: app.staticTexts["subject-search-summary"])
        tap(app.buttons["subject-search-result-900001"], in: app)
        let detail = app.descendants(matching: .any)["subject-detail-identity"].firstMatch
        XCTAssertTrue(detail.waitForExistence(timeout: 5))
        XCTAssertTrue(detail.label.localizedCaseInsensitiveContains("mountain"))
        tap(app.navigationBars["山, mountain"].buttons["BackButton"], in: app)
        XCTAssertTrue(detail.waitForNonExistence(timeout: 5))
        tap(app.buttons["presented-route-dismiss"], in: app)
        tap(app.tabBars.buttons["Settings"], in: app)
        tap(app.buttons["settings-community"], in: app)
        XCTAssertTrue(app.staticTexts["Example discussion"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["external-handoff-community"].exists)
        XCTAssertFalse(app.buttons["community-session-link"].exists)
        let topic = app.buttons["community-topic--1"]
        tap(topic, in: app)
        let notice = app.descendants(matching: .any)["community-topic-reader-notice"].firstMatch
        XCTAssertTrue(notice.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["external-handoff-community"].exists)
        XCTAssertFalse(app.buttons["community-copy-post-link"].exists)
        XCTAssertFalse(app.buttons["community-share-post"].exists)
        XCTAssertFalse(app.buttons["community-reply"].exists)
        XCTAssertFalse(app.staticTexts["External network requests are disabled for UI tests"].exists)
    }

    func testLargerTextSettingsExitRestoresOriginalThemeAndHidesAccountTools() throws {
        let app = openSample(from: "signedOut", appearance: .dark, largerText: true)
        XCTAssertTrue(app.buttons["sample-account-exit"].isHittable)
        tap(app.tabBars.buttons["Settings"], in: app)
        tap(app.buttons["settings-appearance"], in: app)
        let matcha = app.buttons["appearance-theme-matcha"]
        tap(matcha, in: app)
        XCTAssertEqual(matcha.value as? String, "Selected")
        exitSample(in: app)
        tap(app.buttons["sample-account-open"], in: app)
        tap(app.tabBars.buttons["Settings"], in: app)
        tap(app.buttons["settings-appearance"], in: app)
        XCTAssertTrue(matcha.waitForExistence(timeout: 5))
        XCTAssertNotEqual(matcha.value as? String, "Selected")
        tap(app.navigationBars["Appearance"].buttons["BackButton"], in: app)
        tap(app.buttons["settings-data-account"], in: app)
        let exit = app.buttons["settings-exit-sample"]
        XCTAssertTrue(exit.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Authentication"].exists)
        XCTAssertFalse(app.buttons["Manage API Tokens"].exists)
        XCTAssertFalse(app.buttons["settings-sign-out"].exists)
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .textClipped, .trait])
        tap(exit, in: app)
        XCTAssertTrue(app.buttons["sample-show-reading"].waitForExistence(timeout: 5))
        tap(app.buttons["sample-done"], in: app)
        XCTAssertTrue(app.secureTextFields["wanikani-api-token-field"].waitForExistence(timeout: 5))
    }

    private func openSample(
        from state: String, appearance: UITestAppearance = .light, largerText: Bool = false
    ) -> XCUIApplication {
        let app = UITestApplicationFactory.make(authenticationState: state, appearance: appearance)
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountScenario", "activeMidLevel", "-FixtureResetPersistentState"
        ]
        if largerText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"]
        }
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        application = app
        app.launch()
        tap(app.buttons["Try a sample"], in: app)
        tap(app.buttons["sample-account-open"], in: app)
        XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["sample-account-guide"].isHittable)
        return app
    }

    private func exitSample(in app: XCUIApplication) {
        tap(app.buttons["sample-account-exit"], in: app)
        XCTAssertTrue(app.buttons["sample-show-reading"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.tabBars.buttons["Today"].exists)
    }

    private func submit(_ answer: String, prefix: String, in app: XCUIApplication) {
        let field = app.textFields["\(prefix)-answer-field"]
        tap(field, in: app)
        field.typeText(answer)
        let submit = app.buttons["\(prefix)-submit-button"]
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        UITestNativeControl.waitForSubmit(submit, above: app.keyboards.firstMatch)
        XCTAssertTrue(submit.isHittable)
        XCTAssertLessThanOrEqual(submit.frame.maxY, app.keyboards.firstMatch.frame.minY)
        submit.tap()
    }

    private func expectCount(_ count: Int, for label: String, in app: XCUIApplication) {
        let ready = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true AND value == %@", "\(count) available"),
            object: app.scrollViews.buttons[label]
        )
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 6), .completed)
    }

    private func expectLabel(_ label: String, on element: XCUIElement) {
        let ready = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true AND label == %@", label), object: element
        )
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 5), .completed)
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<8 {
            if element.waitForExistence(timeout: 1), element.isHittable { break }
            if element.exists && element.frame.midY < app.frame.midY { app.swipeDown() } else { app.swipeUp() }
        }
        let ready = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true AND enabled == true"),
            object: element
        )
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 5), .completed)
        XCTAssertTrue(element.isHittable)
    }

    private func tap(_ element: XCUIElement, in app: XCUIApplication) {
        reveal(element, in: app)
        element.tap()
    }
}
