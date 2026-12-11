import UIKit
import XCTest

@MainActor
final class StudyHeaderUITests: XCTestCase {
    private var application: XCUIApplication?

    override func setUpWithError() throws { continueAfterFailure = false }
    override func tearDownWithError() throws { application?.terminate() }

    func test_primaryHeadersEmbedCustomizationWithoutEmptyNavigationRows() {
        for appearance in [UITestAppearance.light, .dark] {
            let app = launch(appearance: appearance)
            let title = app.staticTexts["app-screen-title"]
            XCTAssertTrue(title.waitForExistence(timeout: 5))
            let todayY = title.frame.minY
            XCTAssertFalse(app.navigationBars.firstMatch.exists)
            let customize = app.buttons["dashboard-open-widget-customization"]
            XCTAssertTrue(customize.isHittable)
            XCTAssertEqual(customize.frame.minY, todayY, accuracy: 2)
            XCTAssertGreaterThanOrEqual(customize.frame.width, 44)
            XCTAssertGreaterThanOrEqual(customize.frame.height, 44)
            let search = app.buttons["today-tool-search"]
            XCTAssertTrue(search.isHittable)
            XCTAssertGreaterThanOrEqual(search.frame.width, 44)
            XCTAssertGreaterThanOrEqual(search.frame.height, 44)
            XCTAssertEqual(search.frame.minY, todayY, accuracy: 2)
            XCTAssertFalse(search.frame.intersects(customize.frame))
            XCTAssertFalse(search.frame.intersects(title.frame))
            customize.tap()
            XCTAssertTrue(app.navigationBars["Customize Today"].waitForExistence(timeout: 5))
            app.buttons["Done"].tap()
            app.tabBars.buttons["Progress"].tap()
            XCTAssertTrue(title.waitForExistence(timeout: 5))
            XCTAssertFalse(app.navigationBars.firstMatch.exists)
            XCTAssertEqual(title.frame.minY, todayY, accuracy: 2)
            app.tabBars.buttons["Lessons"].tap()
            let lessonIdentity = app.descendants(matching: .any)
                .matching(identifier: "lesson-subject-identity").firstMatch
            XCTAssertTrue(lessonIdentity.waitForExistence(timeout: 5))
            XCTAssertTrue(lessonIdentity.isHittable)
            XCTAssertFalse(title.exists, "Studying has one subject identity instead of a duplicate hero")
            XCTAssertFalse(app.buttons["progress-refresh"].exists)
            app.terminate()
        }
    }

    func test_largestTextKeepsHeadersAndStudyControlsReachable() {
        // This journey traverses long coverage and forecast text before entering lessons.
        executionTimeAllowance = 180
        let app = launch(appearance: .dark, arguments: [
            "-UIPreferredContentSizeCategoryName",
            UIContentSizeCategory.accessibilityExtraExtraExtraLarge.rawValue
        ])
        let customize = app.buttons["dashboard-open-widget-customization"]
        let title = app.staticTexts["app-screen-title"]
        XCTAssertTrue(customize.waitForExistence(timeout: 5))
        XCTAssertTrue(customize.isHittable)
        XCTAssertTrue(title.isHittable)
        XCTAssertFalse(title.frame.intersects(customize.frame))
        let search = app.buttons["today-tool-search"]
        XCTAssertTrue(search.isHittable)
        XCTAssertFalse(search.frame.intersects(title.frame))
        XCTAssertFalse(search.frame.intersects(customize.frame))
        XCTAssertTrue(app.frame.contains(search.frame))
        XCTAssertTrue(app.frame.contains(customize.frame))
        customize.tap()
        XCTAssertTrue(app.navigationBars["Customize Today"].waitForExistence(timeout: 5))
        app.buttons["Done"].tap()
        XCTAssertTrue(customize.waitForExistence(timeout: 5))
        XCTAssertTrue(customize.isHittable)
        app.tabBars.buttons["Progress"].tap()
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertTrue(title.isHittable)
        let level = app.descendants(matching: .any)["progress-level-card"]
        XCTAssertTrue(level.waitForExistence(timeout: 5))
        for _ in 0..<8 where !level.isHittable { app.swipeUp() }
        XCTAssertTrue(level.isHittable)
        let addPeriod = app.buttons["progress-add-review-period"]
        // The retained-history coverage card expands substantially at Accessibility XXXL.
        for _ in 0..<32 where !addPeriod.isHittable { app.swipeUp() }
        XCTAssertTrue(addPeriod.isHittable, "Progress controls must remain reachable at largest text")
        app.tabBars.buttons["Today"].tap()
        let lessons = app.scrollViews.buttons["Today’s Lessons"]
        waitForLessons(lessons)
        LessonUITestViewport.reveal(lessons, in: app)
        XCTAssertTrue(lessons.isHittable)
        lessons.tap()

        assertLargestLessonNavigation(in: app)
    }

    private func assertLargestLessonNavigation(in app: XCUIApplication) {
        let title = app.descendants(matching: .any)
            .matching(identifier: "lesson-subject-identity").firstMatch
        // activeMidLevel studies three subjects before offering the quiz.
        let nextSubject = app.buttons["lesson-next-subject-button"]
        for _ in 0..<2 {
            wait(for: [XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "exists == true AND enabled == true"),
                object: nextSubject
            )], timeout: 5)
            XCTAssertTrue(title.isHittable)
            XCTAssertTrue(nextSubject.isHittable, "Study navigation must remain reachable at largest text")
            let previousSubject = title.label
            nextSubject.tap()
            wait(for: [XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "label != %@", previousSubject), object: title
            )], timeout: 5)
        }
        let startQuiz = app.buttons["lesson-start-quiz-button"]
        wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true AND enabled == true"), object: startQuiz
        )], timeout: 5)
        XCTAssertTrue(title.isHittable)
        XCTAssertTrue(startQuiz.isHittable, "Lesson navigation must remain reachable at largest text")
    }

    func test_progressPullRefreshWithoutToolbarButton() {
        assertProgressRefreshWithoutToolbarButton { app in
            pullToRefresh(app)
        }
    }

    func test_progressForegroundRefreshWithoutToolbarButton() {
        assertProgressRefreshWithoutToolbarButton { app in
            XCUIDevice.shared.press(.home)
            app.activate()
        }
    }

    private func assertProgressRefreshWithoutToolbarButton(
        performRefresh: (XCUIApplication) -> Void
    ) {
        let app = launch(arguments: ["-FixtureProgressCorrectPercentage"])
        app.tabBars.buttons["Progress"].tap()
        let freshness = app.descendants(matching: .any)
            .matching(identifier: "progress-freshness")
            .matching(NSPredicate(format: "label BEGINSWITH %@", "Core data synced")).firstMatch
        XCTAssertTrue(freshness.waitForExistence(timeout: 5))
        let before = freshness.label
        performRefresh(app)
        wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label != %@", before), object: freshness
        )], timeout: 5)
        XCTAssertFalse(app.buttons["progress-refresh"].exists)
        app.terminate()
    }

    func test_todayRefreshFailureRetainsCountsAndExposesRetry() {
        let app = launch(arguments: [
            "-FixtureDashboardFailure", "offline", "-FixtureDashboardFailurePhase", "refresh"
        ])
        let lessons = app.scrollViews.buttons["Today’s Lessons"]
        waitForLessons(lessons)
        pullToRefresh(app)
        let retry = app.buttons["dashboard-refresh-retry"]
        for _ in 0..<5 where !retry.isHittable { app.swipeUp() }
        XCTAssertTrue(retry.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["dashboard-refresh-error"].exists)
        XCTAssertEqual(lessons.value as? String, "3 available")
        retry.tap()
        XCTAssertTrue(retry.waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["dashboard-refresh-error"].exists)
        XCTAssertEqual(lessons.value as? String, "3 available")
    }

    func test_todayForegroundRefreshRetainsContent() {
        let app = launch(arguments: ["-FixtureDashboardLoading"])
        let lessons = app.scrollViews.buttons["Today’s Lessons"]
        waitForLessons(lessons, timeout: 12)
        XCUIDevice.shared.press(.home)
        app.activate()
        let refreshing = app.descendants(matching: .any)["dashboard-refreshing"]
        XCTAssertTrue(refreshing.waitForExistence(timeout: 5))
        XCTAssertEqual(lessons.value as? String, "3 available")
        XCTAssertTrue(refreshing.waitForNonExistence(timeout: 12))
        XCTAssertFalse(app.buttons["dashboard-refresh"].exists)
    }

    func test_lessonSynonymSavesInlineAndGrades() {
        let app = launch(
            fixtureScenario: "lessons", legacyScenario: "lessonReadingHierarchy",
            arguments: ["-UITestingInitialLessons"]
        )
        let addSynonym = app.buttons["lesson-open-synonym"]
        XCTAssertTrue(addSynonym.waitForExistence(timeout: 5))
        LessonUITestViewport.reveal(addSynonym, in: app)
        addSynonym.tap()

        let input = app.textFields["lesson-synonym-field"]
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        input.tap()
        input.typeText("Segment")
        let add = app.buttons["lesson-add-synonym-button"]
        XCTAssertTrue(add.isHittable)
        add.tap()
        let summary = app.descendants(matching: .any)["lesson-user-synonyms"]
        wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS %@", "Segment"), object: summary
        )], timeout: 5)
        XCTAssertTrue(input.waitForNonExistence(timeout: 5))

        let startQuiz = app.buttons["lesson-start-quiz-button"]
        XCTAssertTrue(startQuiz.isHittable)
        startQuiz.tap()
        let answer = app.textFields["lesson-answer-field"]
        XCTAssertTrue(answer.waitForExistence(timeout: 5))
        answer.tap()
        answer.typeText("Segment")
        let submit = app.buttons["lesson-submit-button"]
        XCTAssertTrue(submit.isEnabled && submit.isHittable)
        submit.tap()
        let feedback = app.descendants(matching: .any)["lesson-quiz-feedback"]
        wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label == %@", "Correct. Your answer was accepted."), object: feedback
        )], timeout: 5)
    }

    func test_lessonQuizKeepsNavigationStableAndKanaChartReachable() {
        let app = launch(
            fixtureScenario: "lessons", legacyScenario: "lessonReadingHierarchy",
            arguments: ["-UITestingInitialLessons"]
        )
        let startQuiz = app.buttons["lesson-start-quiz-button"]
        XCTAssertTrue(startQuiz.waitForExistence(timeout: 5))
        XCTAssertFalse(app.navigationBars.firstMatch.exists)
        startQuiz.tap()
        let answer = app.textFields["lesson-answer-field"]
        XCTAssertTrue(answer.waitForExistence(timeout: 5))
        let navigationBar = app.navigationBars.firstMatch
        XCTAssertTrue(navigationBar.waitForExistence(timeout: 5))
        let meaningFrame = navigationBar.frame
        answer.tap()
        answer.typeText("part")
        let submit = app.buttons["lesson-submit-button"]
        XCTAssertTrue(submit.isEnabled && submit.isHittable)
        submit.tap()
        wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label == %@", "Continue"), object: submit
        )], timeout: 5)
        submit.tap()
        let chart = app.buttons["lesson-kana-chart-button"]
        XCTAssertTrue(chart.waitForExistence(timeout: 5))
        XCTAssertTrue(chart.isHittable)
        XCTAssertEqual(navigationBar.frame.minY, meaningFrame.minY, accuracy: 2)
        XCTAssertEqual(navigationBar.frame.height, meaningFrame.height, accuracy: 2)
        chart.tap()
        let chartBar = app.navigationBars["Kana Chart"]
        XCTAssertTrue(chartBar.waitForExistence(timeout: 5))
        chartBar.buttons["Done"].tap()
        XCTAssertTrue(chartBar.waitForNonExistence(timeout: 5))
        XCTAssertTrue(chart.isHittable)
        XCTAssertEqual(app.staticTexts["lesson-question-label"].label, "Reading")
    }

    private func launch(
        appearance: UITestAppearance = .light, fixtureScenario: String = "activeMidLevel",
        legacyScenario: String? = nil, arguments: [String] = []
    ) -> XCUIApplication {
        application?.terminate()
        let app = UITestApplicationFactory.make(scenario: legacyScenario, appearance: appearance)
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario", fixtureScenario, "-FixtureResetPersistentState"
        ] + arguments
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        application = app
        app.launch()
        return app
    }

    private func waitForLessons(_ lessons: XCUIElement, timeout: TimeInterval = 5) {
        wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true AND value == %@", "3 available"),
            object: lessons
        )], timeout: timeout)
    }

    private func pullToRefresh(_ app: XCUIApplication) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.16))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
        start.press(forDuration: 0.1, thenDragTo: end)
    }
}
