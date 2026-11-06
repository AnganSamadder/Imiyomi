import XCTest

@MainActor
final class LessonSubjectNavigationUITests: XCTestCase {
    private var application: XCUIApplication?

    override func setUpWithError() throws { continueAfterFailure = false }
    override func tearDownWithError() throws { application?.terminate() }

    func test_examplesAndComponents_openDefinitionsAndReturn_light() {
        exerciseNavigation(dark: false)
    }

    func test_examplesAndComponents_openDefinitionsAndReturn_dark() {
        exerciseNavigation(dark: true)
    }

    func test_examplesAndComponents_openDefinitionsAndReturn_largerText() {
        exerciseNavigation(dark: true, largerText: true)
    }

    func test_defaultLessonViewport_showsFirstMnemonicWithoutScrolling() {
        let app = launchLessons(dark: false, largerText: false)
        let identity = app.descendants(matching: .any)
            .matching(identifier: "lesson-subject-identity").firstMatch
        XCTAssertTrue(identity.waitForExistence(timeout: 5))
        for subjectIndex in 0..<3 {
            let mnemonic = app.staticTexts["lesson-meaning-mnemonic"]
            XCTAssertTrue(mnemonic.exists)
            let action = app.buttons[subjectIndex == 2
                ? "lesson-start-quiz-button" : "lesson-next-subject-button"]
            XCTAssertTrue(action.exists)
            let contained = XCTNSPredicateExpectation(
                predicate: NSPredicate { _, _ in
                    mnemonic.frame.minY >= identity.frame.maxY
                        && mnemonic.frame.maxY <= action.frame.minY
                }, object: nil
            )
            XCTAssertEqual(XCTWaiter.wait(for: [contained], timeout: 3), .completed,
                           "First mnemonic must fit in each entry viewport without scrolling")
            captureScreenshot("Initial lesson mnemonic viewport \(subjectIndex + 1)", in: app)
            if subjectIndex < 2 { action.tap() }
        }
    }

    private func exerciseNavigation(dark: Bool, largerText: Bool = false) {
        let app = launchLessons(dark: dark, largerText: largerText)
        let title = app.descendants(matching: .any)
            .matching(identifier: "lesson-subject-identity").firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        let originalTitle = title.label
        let example = app.buttons["lesson-related-subject-201"]
        reveal(example, in: app)
        // Exercise the bottom boundary where a refreshing material card can
        // otherwise clamp the retained scroll offset during navigation.
        app.swipeUp()
        XCTAssertTrue(example.isHittable)
        XCTAssertLessThanOrEqual(example.frame.maxY, app.buttons["lesson-next-subject-button"].frame.minY)
        let exampleY = example.frame.minY
        example.tap()
        assertDefinition(in: app, meaning: "One")
        captureScreenshot("Native definition from lesson - \(dark ? "dark" : "light")", in: app)
        swipeBack(in: app)
        XCTAssertEqual(title.label, originalTitle)
        XCTAssertTrue(example.isHittable)
        XCTAssertEqual(example.frame.minY, exampleY, accuracy: 5, "Back preserves lesson scroll position")

        app.buttons["lesson-next-subject-button"].tap()
        XCTAssertNotEqual(title.label, originalTitle)
        let schoolTitle = title.label
        let component = app.buttons["lesson-related-subject-202"]
        reveal(component, in: app)
        component.tap()
        assertDefinition(in: app, meaning: "Tree")
        app.navigationBars.firstMatch.buttons.element(boundBy: 0).tap()
        XCTAssertEqual(title.label, schoolTitle)

        let vocabulary = app.buttons["lesson-related-subject-102"]
        reveal(vocabulary, in: app)
        vocabulary.tap()
        assertDefinition(in: app, meaning: "School")
        let nested = app.buttons["subject-detail-components-101"]
        reveal(nested, in: app)
        nested.tap()
        assertDefinition(in: app, meaning: "School")
        swipeBack(in: app)
        swipeBack(in: app)
        XCTAssertEqual(title.label, schoolTitle)
        XCTAssertTrue(vocabulary.isHittable)
        XCTAssertTrue(app.buttons["lesson-next-subject-button"].isEnabled)
        app.buttons["lesson-previous-subject-button"].tap()
        XCTAssertEqual(title.label, originalTitle)
        app.buttons["lesson-next-subject-button"].tap()
        XCTAssertEqual(title.label, schoolTitle)
        reveal(vocabulary, in: app)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Lesson example links - \(dark ? "dark" : "light") - \(largerText ? "larger" : "default")"
        attachment.lifetime = .keepAlways
        add(attachment)
        XCTAssertFalse(app.staticTexts["External network requests are disabled for UI tests"].exists)
    }

    private func captureScreenshot(_ name: String, in app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func launchLessons(dark: Bool, largerText: Bool) -> XCUIApplication {
        var arguments = [String]()
        if largerText {
            arguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"]
        }
        let app = UITestApplicationFactory.make(appearance: dark ? .dark : .light)
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario", "activeMidLevel", "-FixtureResetPersistentState"
        ] + arguments
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        application = app
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Lessons"].waitForExistence(timeout: 5))
        app.tabBars.buttons["Lessons"].tap()
        return app
    }

    private func assertDefinition(in app: XCUIApplication, meaning: String) {
        let identity = app.descendants(matching: .any).matching(identifier: "subject-detail-identity").firstMatch
        XCTAssertTrue(identity.waitForExistence(timeout: 5))
        XCTAssertTrue(identity.label.contains(meaning), identity.label)
        XCTAssertFalse(app.buttons["subject-detail-previous"].exists)
        XCTAssertFalse(app.buttons["subject-detail-next"].exists)
        XCTAssertFalse(app.buttons["lesson-next-subject-button"].exists)
    }

    private func swipeBack(in app: XCUIApplication) {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)))
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<12 {
            guard element.exists else {
                app.swipeUp()
                continue
            }
            let frame = element.frame
            let bottom = visibleContentBottom(in: app)
            if element.isHittable, frame.minY >= visibleContentTop(in: app), frame.maxY <= bottom { break }
            if frame.minY < visibleContentTop(in: app) { app.swipeDown() } else { app.swipeUp() }
        }
        XCTAssertTrue(element.isHittable)
        XCTAssertGreaterThanOrEqual(element.frame.minY, visibleContentTop(in: app))
        XCTAssertLessThanOrEqual(element.frame.maxY, visibleContentBottom(in: app),
                                 "The complete control must clear fixed navigation before tapping")
    }

    private func visibleContentTop(in app: XCUIApplication) -> CGFloat {
        let navigation = app.navigationBars.firstMatch
        return navigation.exists ? navigation.frame.maxY : app.statusBars.firstMatch.frame.maxY
    }

    private func visibleContentBottom(in app: XCUIApplication) -> CGFloat {
        let next = app.buttons["lesson-next-subject-button"]
        if next.exists { return next.frame.minY }
        let tabBar = app.tabBars.firstMatch
        return tabBar.exists ? tabBar.frame.minY : app.frame.maxY
    }
}
