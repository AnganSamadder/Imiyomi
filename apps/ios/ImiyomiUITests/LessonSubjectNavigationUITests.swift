import XCTest

@MainActor
final class LessonSubjectNavigationUITests: XCTestCase {
    private var application: XCUIApplication?

    override func setUpWithError() throws {
        continueAfterFailure = false
        executionTimeAllowance = 180
    }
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

    func test_cancelLessonPicker_revealsSameSubjectHeaderAtLargerText() {
        let app = launchLessons(dark: true, largerText: true)
        let identity = app.descendants(matching: .any)
            .matching(identifier: "lesson-subject-identity").firstMatch
        XCTAssertTrue(identity.waitForExistence(timeout: 5))
        let subject = identity.label
        let phase = app.staticTexts["lesson-study-phase"]
        let picker = app.buttons["lesson-picker-button"]
        reveal(picker, in: app)
        XCTAssertFalse(phase.isHittable)
        picker.tap()
        let cancel = app.navigationBars["Lesson Picker"].buttons["Cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        cancel.tap()

        waitForHeader(phase, identity: identity)
        XCTAssertEqual(identity.label, subject)
        captureScreenshot("Cancelled lesson picker at larger text", in: app)
    }

    func test_lessonPickerBatch_revealsSameSubjectHeader_light() {
        exercisePickerBatch(subject: "Barb", dark: false, largerText: true)
    }

    func test_lessonPickerBatch_revealsChangedSubjectHeader_dark() {
        exercisePickerBatch(subject: "Big", dark: true, largerText: true)
    }

    private func exercisePickerBatch(subject: String, dark: Bool, largerText: Bool) {
        let app = launchLessons(dark: dark, largerText: largerText, scenario: "newUserFirstLessons")
        let identity = app.descendants(matching: .any)
            .matching(identifier: "lesson-subject-identity").firstMatch
        XCTAssertTrue(identity.waitForExistence(timeout: 5))
        XCTAssertTrue(identity.label.contains("Barb"), identity.label)
        let phase = app.staticTexts["lesson-study-phase"]
        let picker = app.buttons["lesson-picker-button"]
        reveal(picker, in: app)
        if phase.isHittable { app.swipeUp() }
        XCTAssertFalse(phase.isHittable)
        XCTAssertTrue(picker.isHittable)
        picker.tap()

        XCTAssertTrue(app.navigationBars["Lesson Picker"].waitForExistence(timeout: 5))
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", subject + ",")).firstMatch
        let footer = app.staticTexts["Configured batch size will be used"]
        XCTAssertTrue(footer.waitForExistence(timeout: 5))
        // A partially visible row can report as hittable while its center is under Batch, Please.
        if row.exists, row.frame.maxY > footer.frame.minY {
            captureScreenshot("Lesson picker before revealing \(subject)", in: app)
        }
        LessonUITestViewport.reveal(row, in: app, above: footer)
        XCTAssertTrue(row.isHittable)
        XCTAssertLessThanOrEqual(row.frame.maxY, footer.frame.minY)
        row.tap()
        XCTAssertEqual(row.value as? String, "Selected")
        app.buttons["lesson-picker-batch-button"].tap()

        XCTAssertTrue(app.navigationBars["Lesson Picker"].waitForNonExistence(timeout: 5))
        waitForHeader(phase, identity: identity)
        XCTAssertEqual(phase.label, "Subject 1/1")
        XCTAssertTrue(identity.label.contains(subject), identity.label)
        captureScreenshot("Lesson picker batch - \(subject)", in: app)
    }

    private func waitForHeader(_ phase: XCUIElement, identity: XCUIElement) {
        let headerVisible = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            phase.exists && phase.isHittable && identity.isHittable
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [headerVisible], timeout: 5), .completed)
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

    private func launchLessons(
        dark: Bool, largerText: Bool, scenario: String = "activeMidLevel"
    ) -> XCUIApplication {
        var arguments = [String]()
        if largerText {
            arguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"]
        }
        let app = UITestApplicationFactory.make(appearance: dark ? .dark : .light)
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario", scenario, "-FixtureResetPersistentState"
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
        LessonUITestViewport.reveal(element, in: app)
    }
}

@MainActor
enum LessonUITestViewport {
    static func reveal(_ element: XCUIElement, in app: XCUIApplication, above fixedFooter: XCUIElement? = nil) {
        for _ in 0..<16 {
            guard element.exists else { app.swipeUp(); continue }
            let frame = element.frame
            let viewport = contentFrame(in: app, above: fixedFooter)
            if element.isHittable, viewport.contains(frame) { break }
            let movesDown = frame.minY < viewport.minY
            let missing = movesDown ? viewport.minY - frame.minY : frame.maxY - viewport.maxY
            let distance = min(max(missing + 16, 40), viewport.height / 2)
            let startY = movesDown ? viewport.minY + 40 : viewport.maxY - 40
            let start = app.coordinate(withNormalizedOffset: .zero).withOffset(
                CGVector(dx: app.frame.width / 2, dy: startY - app.frame.minY)
            )
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(
                CGVector(dx: 0, dy: movesDown ? distance : -distance)
            ))
        }
        guard element.exists else {
            XCTFail("The requested lesson control must exist after bounded scrolling.")
            return
        }
        XCTAssertTrue(element.isHittable)
        XCTAssertTrue(contentFrame(in: app, above: fixedFooter).contains(element.frame),
                      "The complete control must clear fixed navigation before tapping")
    }

    private static func contentFrame(in app: XCUIApplication, above fixedFooter: XCUIElement?) -> CGRect {
        let navigation = app.navigationBars.firstMatch
        let top = navigation.exists ? navigation.frame.maxY : app.frame.minY + 62
        var bottom = app.tabBars.firstMatch.exists ? app.tabBars.firstMatch.frame.minY : app.frame.maxY
        if let fixedFooter { bottom = min(bottom, fixedFooter.frame.minY) }
        for id in [
            "lesson-previous-subject-button", "lesson-next-subject-button",
            "lesson-start-quiz-button", "lesson-finish-content-replay-button"
        ] {
            let footer = app.buttons[id]
            if footer.exists { bottom = min(bottom, footer.frame.minY) }
        }
        return CGRect(x: app.frame.minX, y: top, width: app.frame.width, height: bottom - top)
    }
}
