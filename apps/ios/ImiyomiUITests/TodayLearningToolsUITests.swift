import XCTest

@MainActor
final class TodayLearningToolsUITests: XCTestCase {
    private var application: XCUIApplication?

    override func setUpWithError() throws {
        continueAfterFailure = false
        // Search and catalog navigation must preserve an unfinished review.
        executionTimeAllowance = 180
    }
    override func tearDownWithError() throws { application?.terminate() }

    func testFixtureRunIDMatchesTransportMarkerNamespace() throws {
        let app = UITestApplicationFactory.make(appearance: .light)
        let actual = try XCTUnwrap(app.launchEnvironment["WANIKANI_UI_TEST_RUN_ID"])
        XCTAssertFalse(actual.isEmpty)
        if let expected = ProcessInfo.processInfo.environment["WANIKANI_UI_TEST_RUN_ID"],
           !expected.isEmpty, !expected.hasPrefix("$(") {
            XCTAssertEqual(actual, expected)
        }
    }

    func testTodayToolsPreserveStudyDraft_light() { exercise(appearance: .light) }
    func testTodayToolsPreserveStudyDraft_dark() { exercise(appearance: .dark) }
    func testTodayToolsPreserveStudyDraft_accessibilityXXXL() {
        exercise(appearance: .dark, largerText: true)
    }

    func testProgressSubjectsReplacesSettingsShortcuts() {
        let app = launchActiveAccount(appearance: .light, largerText: false)
        app.tabBars.buttons["Progress"].tap()
        let browse = app.buttons["progress-browse-subjects"]
        XCTAssertTrue(browse.waitForExistence(timeout: 5),
                      "Progress must expose Subjects even when Today’s study widgets are hidden.")
        XCTAssertTrue(browse.isHittable)
        browse.tap()
        let catalog = app.descendants(matching: .any)
            .matching(identifier: "subject-catalog-type-picker").firstMatch
        XCTAssertTrue(catalog.waitForExistence(timeout: 5))
        app.buttons["presented-route-dismiss"].tap()
        XCTAssertTrue(app.tabBars.buttons["Progress"].isSelected)
        XCTAssertTrue(browse.isHittable)
        app.tabBars.buttons["Settings"].tap()
        XCTAssertTrue(app.buttons["settings-study"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["settings-subjects"].exists)
        XCTAssertFalse(app.buttons["settings-extra-study"].exists)
        XCTAssertFalse(app.staticTexts["Study and Content"].exists)
    }

    func testProgressSubjectsRemainsAvailableWhenProgressFails() {
        let app = UITestApplicationFactory.make(authenticated: true, scenario: "progressRecovery", appearance: .dark)
        app.launchArguments += ["-FixtureAccountScenario", "activeMidLevel", "-FixtureResetPersistentState"]
        application = app
        app.launch()
        app.tabBars.buttons["Progress"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["progress-error"].waitForExistence(timeout: 5))
        let browse = app.buttons["progress-browse-subjects"]
        XCTAssertTrue(browse.isHittable)
        browse.tap()
        let catalog = app.descendants(matching: .any)
            .matching(identifier: "subject-catalog-type-picker").firstMatch
        XCTAssertTrue(catalog.waitForExistence(timeout: 5))
        app.buttons["presented-route-dismiss"].tap()
        XCTAssertTrue(app.tabBars.buttons["Progress"].isSelected)
        XCTAssertTrue(browse.isHittable)
    }

    private func exercise(appearance: UITestAppearance, largerText: Bool = false) {
        let app = launchActiveAccount(appearance: appearance, largerText: largerText)
        assertFiveTabs(in: app)
        app.tabBars.buttons["Reviews"].tap()
        let answer = app.textFields["review-answer-field"]
        XCTAssertTrue(answer.waitForExistence(timeout: 5))
        let prompt = app.staticTexts["app-screen-title"].label
        let remaining = app.staticTexts.matching(
            NSPredicate(format: "label MATCHES %@", "[0-9]+ questions? left")
        ).firstMatch
        XCTAssertTrue(remaining.waitForExistence(timeout: 5))
        let originalRemaining = remaining.label
        answer.tap()
        answer.typeText("draft")
        let draft = answer.value as? String
        XCTAssertNotNil(draft)
        XCTAssertFalse(draft?.isEmpty ?? true)
        dismissReviewKeyboard(in: app)

        app.tabBars.buttons["Today"].tap()
        openTool("search", in: app, largerText: largerText)
        exerciseSearch(in: app)
        openTool("subjects", in: app, largerText: largerText)
        let catalog = app.descendants(matching: .any)
            .matching(identifier: "subject-catalog-type-picker").firstMatch
        XCTAssertTrue(catalog.waitForExistence(timeout: 5))
        reveal(catalog, in: app)
        dismissTool(in: app, waitingFor: catalog)

        assertCustomLayout(in: app)
        assertFiveTabs(in: app)
        capture("today-tools-\(appearance.rawValue)-\(largerText ? "AXXXXL" : "standard")", in: app)

        app.tabBars.buttons["Reviews"].tap()
        XCTAssertTrue(answer.waitForExistence(timeout: 5))
        XCTAssertEqual(answer.value as? String, draft)
        XCTAssertEqual(app.staticTexts["app-screen-title"].label, prompt)
        XCTAssertEqual(remaining.label, originalRemaining)
        XCTAssertFalse(app.staticTexts["review-answer-result"].exists)
        reveal(answer, in: app)
        capture("today-tools-review-draft-\(appearance.rawValue)-\(largerText ? "AXXXXL" : "standard")", in: app)
    }

    private func launchActiveAccount(
        appearance: UITestAppearance, largerText: Bool, customLayout: Bool = true
    ) -> XCUIApplication {
        let app = UITestApplicationFactory.make(appearance: appearance)
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario", "activeMidLevel", "-FixtureResetPersistentState"
        ]
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        if largerText {
            app.launchArguments += [
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
            ]
        }
        application = app

        if appearance == .light {
            // Check the ordinary account's header shortcut before loading a custom layout.
            app.launch()
            XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 5))
            app.tabBars.buttons["Today"].tap()
            XCTAssertTrue(app.buttons["today-tool-search"].waitForExistence(timeout: 5),
                          "Today must expose Search independently of its configurable widgets.")
            app.terminate()
        }

        if customLayout { app.launchArguments.append("-FixtureTodayToolsCustomLayout") }
        app.launch()
        return app
    }

    private func exerciseSearch(in app: XCUIApplication) {
        let field = app.textFields["subject-search-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        reveal(field, in: app)
        field.tap()
        field.typeText("room")
        let submit = app.keyboards.buttons["Search"]
        XCTAssertTrue(submit.waitForExistence(timeout: 5))
        submit.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        let summary = app.staticTexts["subject-search-summary"]
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        let originalSummary = summary.label
        XCTAssertEqual(originalSummary, "1 result found for room")
        // browserSubjects declares vocabulary 301 as 部屋 / Room / へや.
        let room = app.buttons["subject-search-result-301"]
        // Search renders result cards lazily below its filters and page controls.
        reveal(room, in: app, maxScrolls: 6)
        XCTAssertTrue(room.exists)
        room.tap()
        let identity = app.descendants(matching: .any)
            .matching(identifier: "subject-detail-identity").firstMatch
        XCTAssertTrue(identity.waitForExistence(timeout: 5))
        XCTAssertTrue(identity.label.contains("Room"), identity.label)
        let detailBar = app.navigationBars["部屋, Room"]
        XCTAssertTrue(detailBar.waitForExistence(timeout: 5))
        detailBar.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(identity.waitForNonExistence(timeout: 5))
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        dismissTool(in: app, waitingFor: field)
        let reopen = app.buttons["today-tool-search"]
        reveal(reopen, in: app, scrollDown: true)
        reopen.tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        // Reopening starts at the header; accessibility text can put the field below it.
        reveal(field, in: app, maxScrolls: 6)
        XCTAssertEqual(field.value as? String, "room")
        XCTAssertEqual(summary.label, originalSummary)
        reveal(room, in: app, maxScrolls: 6)
        XCTAssertTrue(room.isHittable, "Reopening Search retains its actionable result.")
        dismissTool(in: app, waitingFor: field)
    }

    func testDefaultTodayExtraStudyRetainsSessionWithoutDuplicateLinks() {
        let app = launchActiveAccount(appearance: .light, largerText: false, customLayout: false)
        assertNoDuplicateLinks(in: app)
        let practice = app.buttons["dashboard-extra-study-recentLessons"]
        XCTAssertTrue(practice.waitForExistence(timeout: 5))
        reveal(practice, in: app, maxScrolls: 16)
        XCTAssertTrue(practice.isEnabled)
        practice.tap()
        let prompt = app.descendants(matching: .any)
            .matching(identifier: "extra-study-prompt").firstMatch
        let progress = app.staticTexts["extra-study-item-progress"]
        XCTAssertTrue(prompt.waitForExistence(timeout: 5))
        XCTAssertTrue(progress.waitForExistence(timeout: 5))
        let originalPrompt = prompt.label
        let originalProgress = progress.label
        XCTAssertFalse(originalPrompt.isEmpty)
        XCTAssertFalse(originalProgress.isEmpty)
        dismissTool(in: app, waitingFor: prompt)
        let resume = app.buttons["dashboard-extra-study-recentLessons"]
        XCTAssertTrue(resume.waitForExistence(timeout: 5))
        reveal(resume, in: app, maxScrolls: 16)
        resume.tap()
        XCTAssertTrue(prompt.waitForExistence(timeout: 5))
        XCTAssertEqual(prompt.label, originalPrompt)
        XCTAssertEqual(progress.label, originalProgress)
        XCTAssertFalse(app.staticTexts["extra-study-correct"].exists)
        XCTAssertFalse(app.staticTexts["extra-study-incorrect"].exists)
        dismissTool(in: app, waitingFor: prompt)
        assertNoDuplicateLinks(in: app)
        capture("today-extra-study-without-duplicate-links", in: app)
    }

    private func assertNoDuplicateLinks(in app: XCUIApplication) {
        XCTAssertFalse(app.descendants(matching: .any)["today-study-links"].exists)
        XCTAssertFalse(app.buttons["today-tool-subjects"].exists)
        XCTAssertFalse(app.buttons["today-tool-extra-study"].exists)
    }

    private func openTool(_ name: String, in app: XCUIApplication, largerText: Bool) {
        if name == "subjects" { app.tabBars.buttons["Progress"].tap() }
        let tool = app.buttons[name == "subjects" ? "progress-browse-subjects" : "today-tool-\(name)"]
        // Custom forecasts-first layouts can be taller than the ordinary Today layout.
        reveal(tool, in: app, maxScrolls: largerText ? 16 : 3, scrollDown: name == "search")
        XCTAssertTrue(tool.exists)
        XCTAssertFalse(tool.label.isEmpty)
        tool.tap()
        XCTAssertTrue(app.buttons["presented-route-dismiss"].waitForExistence(timeout: 5))
    }

    private func dismissTool(in app: XCUIApplication, waitingFor content: XCUIElement) {
        let done = app.buttons["presented-route-dismiss"]
        XCTAssertTrue(done.isHittable)
        done.tap()
        XCTAssertTrue(content.waitForNonExistence(timeout: 5))
        app.tabBars.buttons["Today"].tap()
        XCTAssertTrue(app.tabBars.buttons["Today"].isSelected)
    }

    private func assertCustomLayout(in app: XCUIApplication) {
        let firstGroup = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "dashboard-widget-group-")
        ).firstMatch
        XCTAssertTrue(firstGroup.waitForExistence(timeout: 5))
        XCTAssertTrue(firstGroup.staticTexts["Review Forecast"].exists,
                      "The custom forecasts-first widget order must survive tool navigation.")
        let search = app.buttons["today-tool-search"]
        XCTAssertLessThanOrEqual(search.frame.maxY, firstGroup.frame.minY,
                                 "The small Search icon belongs in the existing header.")
        XCTAssertFalse(app.descendants(matching: .any)["today-learning-tools"].exists,
                       "The prominent three-button row must not return.")
        assertNoDuplicateLinks(in: app)
        // Today uses a VStack, so these widget controls are queryable even offscreen.
        XCTAssertFalse(app.buttons["dashboard-open-extra-study"].exists)
        XCTAssertFalse(app.buttons["dashboard-extra-study-recentLessons"].exists)
    }

    private func assertFiveTabs(in app: XCUIApplication) {
        XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.tabBars.buttons.count, 5)
        for title in ["Today", "Reviews", "Lessons", "Progress", "Settings"] {
            XCTAssertTrue(app.tabBars.buttons[title].exists)
        }
    }

    private func reveal(
        _ element: XCUIElement, in app: XCUIApplication,
        maxScrolls: Int = 4, scrollDown: Bool = false
    ) {
        for _ in 0..<maxScrolls {
            if element.exists && element.isHittable { break }
            if scrollDown {
                app.swipeDown()
            } else {
                app.swipeUp()
            }
        }
        XCTAssertTrue(element.exists && element.isHittable,
                      "Control must remain reachable with bounded scrolling: \(element.identifier)")
    }

    private func dismissReviewKeyboard(in app: XCUIApplication) {
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        let top = app.navigationBars.firstMatch.frame.maxY + 25
        let bottom = app.keyboards.firstMatch.frame.minY - 25
        let start = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 8, dy: top))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: bottom - top)))
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
    }

    private func capture(_ name: String, in app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

extension TodayLearningToolsUITests {
    func testForecastControlsRetainIndependentChoicesAndCustomLayoutAcrossRelaunch() {
        let app = launchActiveAccount(appearance: .dark, largerText: false)
        assertCustomLayout(in: app)
        setForecastOption("dashboard-forecast-toggle-next-24-hours", from: true, in: app)
        setForecastOption("dashboard-forecast-toggle-next-5-days", from: true, in: app)
        XCTAssertFalse(app.staticTexts["Next 24 Hours"].exists)
        XCTAssertFalse(app.staticTexts["Next 5 Days"].exists)
        XCTAssertTrue(forecastMenu(in: app).exists, "Both hidden periods must retain the recovery command.")
        setForecastOption("dashboard-priority-toggle-next-24-hours", from: true, in: app)
        setForecastOption("dashboard-priority-toggle-next-5-days", from: true, in: app)
        setForecastOption("dashboard-forecast-toggle-next-24-hours", from: false, in: app)
        XCTAssertTrue(app.staticTexts["Next 24 Hours"].exists)
        XCTAssertFalse(app.staticTexts["Next 5 Days"].exists)
        setForecastOption("dashboard-forecast-toggle-next-5-days", from: false, in: app)
        setForecastOption("dashboard-priority-toggle-next-5-days", from: false, in: app)
        app.terminate()
        app.launchArguments.removeAll { $0 == "-FixtureResetPersistentState" }
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 5))
        assertCustomLayout(in: app)
        forecastMenu(in: app).tap()
        let expected = [
            ("dashboard-forecast-toggle-next-24-hours", true),
            ("dashboard-forecast-toggle-next-5-days", true),
            ("dashboard-priority-toggle-next-24-hours", false),
            ("dashboard-priority-toggle-next-5-days", true)
        ]
        for (identifier, selected) in expected {
            let option = forecastOption(identifier, in: app)
            XCTAssertTrue(option.waitForExistence(timeout: 5))
            XCTAssertEqual(option.isSelected, selected, "Each period and overlay must restore independently.")
        }
        let firstOption = forecastOption(expected[0].0, in: app)
        // The native popup marks underlying elements non-hittable. Its visible
        // Today heading is outside the popup and dismisses it without an edit.
        app.staticTexts["app-screen-title"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(firstOption.waitForNonExistence(timeout: 5))
        assertCustomLayout(in: app)
        capture("today-forecast-restored-custom-layout", in: app)
    }
}

private extension TodayLearningToolsUITests {
    func forecastMenu(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "dashboard-customize-forecasts").firstMatch
    }

    func setForecastOption(_ identifier: String, from selected: Bool, in app: XCUIApplication) {
        let menu = forecastMenu(in: app)
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        reveal(menu, in: app)
        menu.tap()
        let option = forecastOption(identifier, in: app)
        XCTAssertTrue(option.waitForExistence(timeout: 5))
        XCTAssertEqual(option.isSelected, selected, "The hidden period must retain its independent overlay state.")
        option.tap()
        XCTAssertTrue(option.waitForNonExistence(timeout: 5))
    }

    func forecastOption(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        let identified = app.buttons[identifier]
        if identified.exists { return identified }
        // iOS 27's native menu drops Toggle identifiers but retains titles,
        // selection state, and the Next 24 Hours / Next 5 Days section order.
        let title = identifier.contains("priority-toggle") ? "Show Priority Reviews" : "Show Forecast"
        let options = app.buttons.matching(NSPredicate(format: "label == %@", title))
        XCTAssertTrue(options.element(boundBy: 1).waitForExistence(timeout: 5))
        XCTAssertEqual(options.count, 2)
        return options.element(boundBy: identifier.hasSuffix("next-5-days") ? 1 : 0)
    }
}
