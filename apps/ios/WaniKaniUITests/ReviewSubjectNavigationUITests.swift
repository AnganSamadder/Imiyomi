import XCTest

@MainActor
final class ReviewSubjectNavigationUITests: FixtureUITestCase {
    func test_relatedDefinitions_swipeBackPreservesReviewAndUndo_light() throws {
        try exerciseRelatedDefinitions(appearance: .light)
    }

    func test_relatedDefinitions_swipeBackPreservesReviewAndUndo_dark() throws {
        try exerciseRelatedDefinitions(appearance: .dark)
    }

    private func exerciseRelatedDefinitions(appearance: UITestAppearance) throws {
        let app = UITestApplicationFactory.make(
            authenticated: true, scenario: "reviewVocabulary", appearance: appearance
        )
        app.launchArguments.append("-FixtureReviewSubjectNavigation")
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launchEnvironment["WANIKANI_UI_TEST_RUN_ID"] = "review-definitions-\(UUID().uuidString)"
        app.launch()
        defer {
            assertFixtureIsolation(app)
            app.terminate()
        }
        assertFixtureIsolation(app)
        app.tabBars.buttons["Reviews"].tap()
        let field = app.textFields["review-answer-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        let isMeaning = app.staticTexts["Vocabulary Meaning"].exists
        field.tap()
        field.typeText(isMeaning ? "unrelated" : "ほか")
        let typedAnswer = field.value as? String
        app.keyboards.buttons[isMeaning ? "Return" : "Go"].tap()
        let result = app.staticTexts["review-answer-result"]
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        let feedback = result.value as? String
        let counts = questionCountLabel(in: app)
        let undo = app.buttons["review-undo-button"]
        XCTAssertTrue(undo.exists)
        bringIntoView(app.buttons["review-item-info-button"], in: app)
        app.buttons["review-item-info-button"].tap()
        let reviewTile = app.buttons["review-related-subject-302"]
        bringIntoView(reviewTile, in: app)
        let originalTileY = reviewTile.frame.minY
        reviewTile.tap()
        assertDefinition(app, contains: "Kanji")
        XCTAssertTrue(app.navigationBars.firstMatch.identifier.contains("Part"))

        visitNestedDefinitionsAndSave(in: app)

        swipeBack(in: app)
        XCTAssertTrue(reviewTile.waitForExistence(timeout: 5))
        XCTAssertTrue(reviewTile.isHittable)
        XCTAssertEqual(
            reviewTile.frame.minY, originalTileY, accuracy: 8, "Review scroll position must survive browsing."
        )
        XCTAssertEqual(result.value as? String, feedback)
        XCTAssertTrue((result.value as? String ?? "").contains(typedAnswer ?? ""))
        XCTAssertEqual(questionCountLabel(in: app), counts)
        XCTAssertTrue(undo.exists)
        bringIntoView(undo, in: app, scrollDown: true)
        undo.tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["review-answer-result"].exists)
    }

    private func visitNestedDefinitionsAndSave(in app: XCUIApplication) {
        // Kanji -> radical -> kanji returns on the same native stack.
        let radical = app.buttons["subject-detail-components-311"]
        bringIntoView(radical, in: app)
        radical.tap()
        assertDefinition(app, contains: "Radical")
        pop(app)
        assertDefinition(app, contains: "Kanji")

        // Revisit the reviewed vocabulary from a real definition and save a
        // synonym, preserving its existing meaning and reading notes.
        let vocabulary = app.buttons["subject-detail-amalgamations-301"]
        bringIntoView(vocabulary, in: app)
        vocabulary.tap()
        assertDefinition(app, contains: "Vocabulary")
        bringIntoView(app.buttons["subject-detail-study-material-button"], in: app)
        app.buttons["subject-detail-study-material-button"].tap()
        let meaningNote = app.textViews["subject-detail-meaning-note-editor"]
        XCTAssertTrue(meaningNote.waitForExistence(timeout: 5))
        XCTAssertEqual(meaningNote.value as? String, "Picture a familiar room.")
        XCTAssertEqual(app.textViews["subject-detail-reading-note-editor"].value as? String, "Say へや aloud.")
        let synonym = app.textFields["subject-detail-synonym-field"]
        bringIntoView(synonym, in: app)
        synonym.tap()
        synonym.typeText("Private room")
        app.buttons["subject-detail-add-synonym-button"].tap()
        app.buttons["subject-detail-save-study-material-button"].tap()
        let dismissed = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"),
            object: app.buttons["subject-detail-save-study-material-button"]
        )
        XCTAssertEqual(XCTWaiter.wait(for: [dismissed], timeout: 5), .completed)
        pop(app)
        assertDefinition(app, contains: "Kanji")
    }

    private func questionCountLabel(in app: XCUIApplication) -> String {
        app.staticTexts.matching(
            NSPredicate(format: "label MATCHES %@", "[0-9]+ questions? left")
        ).firstMatch.label
    }

    private func assertDefinition(_ app: XCUIApplication, contains family: String) {
        let identity = app.descendants(matching: .any)["subject-detail-identity"]
        XCTAssertTrue(identity.waitForExistence(timeout: 5))
        let familyAppeared = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS %@", family), object: identity
        )
        XCTAssertEqual(XCTWaiter.wait(for: [familyAppeared], timeout: 5), .completed, identity.label)
        XCTAssertFalse(app.buttons["subject-detail-previous"].exists)
        XCTAssertFalse(app.buttons["subject-detail-next"].exists)
    }

    private func swipeBack(in app: XCUIApplication) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.5))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: end)
    }

    private func pop(_ app: XCUIApplication) {
        app.navigationBars.firstMatch.buttons.element(boundBy: 0).tap()
    }

    private func bringIntoView(_ element: XCUIElement, in app: XCUIApplication, scrollDown: Bool = false) {
        for _ in 0..<18 where !element.isHittable {
            if scrollDown { app.swipeDown() } else { app.swipeUp() }
        }
        XCTAssertTrue(element.isHittable, "Expected visible control: \(element)")
    }
}
