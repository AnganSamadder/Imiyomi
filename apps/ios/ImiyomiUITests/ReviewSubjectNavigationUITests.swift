import XCTest

@MainActor
final class ReviewSubjectNavigationUITests: FixtureUITestCase {
    private struct SubmittedFeedback {
        let isMeaning: Bool
        let answer: String
        let originalCount: String
    }

    func test_relatedDefinitions_swipeBackPreservesReviewAndUndo_light() throws {
        try exerciseRelatedDefinitions(appearance: .light)
    }

    func test_relatedDefinitions_swipeBackPreservesReviewAndUndo_dark() throws {
        try exerciseRelatedDefinitions(appearance: .dark)
    }

    func test_reviewSynonymAddsInOneStepAndGradesAsCorrect() {
        let app = launchReview(appearance: .light)
        defer { app.terminate() }
        let submitted = enterIncorrectFeedback(in: app)
        XCTAssertTrue(submitted.isMeaning)
        openReviewDetails(in: app)
        let open = app.buttons["review-edit-synonyms"]
        bringIntoView(open, in: app)
        open.tap()

        let input = synonymInput(in: app)
        bringIntoView(input, in: app)
        input.tap()
        input.typeText("Living quarters")
        app.buttons["subject-detail-add-synonym-button"].tap()

        let saved = app.descendants(matching: .any)["review-user-synonyms"]
        let confirmed = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS %@", "Living quarters"), object: saved
        )
        XCTAssertEqual(XCTWaiter.wait(for: [confirmed], timeout: 5), .completed)
        XCTAssertFalse(app.buttons["subject-detail-save-study-material-button"].exists)
        let undo = app.buttons["review-undo-button"]
        bringIntoView(undo, in: app, scrollDown: true)
        undo.tap()
        let answer = app.textFields["review-answer-field"]
        XCTAssertTrue(answer.waitForExistence(timeout: 5))
        answer.tap()
        answer.typeText("Living quarters")
        let submit = app.buttons["review-submit-button"]
        waitForEnabled(submit)
        submit.tap()
        let result = app.staticTexts["review-answer-result"]
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertEqual(result.label, "Correct")
    }

    func test_reviewSynonymRetryKeepsTextAndAllowsRemoval() {
        let app = launchReview(appearance: .dark, extraArguments: [
            "-FixtureSubjectStudyMaterialOfflineOnce",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"
        ])
        defer { app.terminate() }
        let submitted = enterIncorrectFeedback(in: app)
        openReviewDetails(in: app)
        if !submitted.isMeaning {
            let meaning = disclosure("review-meaning-details", in: app)
            bringIntoView(meaning, in: app)
            meaning.tap()
        }

        let open = app.buttons["review-edit-synonyms"]
        bringIntoView(open, in: app)
        open.tap()
        let input = synonymInput(in: app)
        bringIntoView(input, in: app)
        input.tap()
        input.typeText("chamber")
        let add = app.buttons["subject-detail-add-synonym-button"]
        XCTAssertFalse(add.isEnabled)
        XCTAssertTrue(app.staticTexts["You’ve already added this synonym."].exists)
        input.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: "chamber".count))
        input.typeText("Private room")
        bringIntoView(add, in: app)
        add.tap()

        let retry = app.buttons["subject-detail-study-material-mutation-retry"]
        XCTAssertTrue(retry.waitForExistence(timeout: 5))
        XCTAssertEqual(input.value as? String, "Private room")
        let summary = app.descendants(matching: .any)["review-user-synonyms"]
        XCTAssertEqual(summary.label, "Chamber")
        bringIntoView(retry, in: app)
        retry.tap()
        let saved = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS %@", "Private room"), object: summary
        )
        XCTAssertEqual(XCTWaiter.wait(for: [saved], timeout: 5), .completed)
        XCTAssertFalse(input.exists)

        let manage = app.buttons["Edit Synonyms"]
        bringIntoView(manage, in: app, scrollDown: true)
        manage.tap()
        let remove = app.buttons["Remove Private room"]
        bringIntoView(remove, in: app, scrollDown: true)
        remove.tap()
        let removed = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"), object: remove
        )
        XCTAssertEqual(XCTWaiter.wait(for: [removed], timeout: 5), .completed)
        XCTAssertTrue(app.buttons["Remove Chamber"].exists)
    }

    func test_retryingInlineSynonymInNotesUpdatesTheSameReviewEditor() {
        let app = launchReview(appearance: .light, extraArguments: ["-FixtureSubjectStudyMaterialOfflineOnce"])
        defer { app.terminate() }
        let submitted = enterIncorrectFeedback(in: app)
        openReviewDetails(in: app)
        if !submitted.isMeaning {
            let meaning = disclosure("review-meaning-details", in: app)
            bringIntoView(meaning, in: app)
            meaning.tap()
        }
        let open = app.buttons["review-edit-synonyms"]
        bringIntoView(open, in: app)
        open.tap()
        let input = synonymInput(in: app)
        bringIntoView(input, in: app)
        input.tap()
        input.typeText("Private room")
        let add = app.buttons["subject-detail-add-synonym-button"]
        bringIntoView(add, in: app)
        add.tap()
        let editNotes = app.buttons["review-edit-notes"]
        bringIntoView(editNotes, in: app)
        editNotes.tap()

        let notes = app.navigationBars["Notes"]
        XCTAssertTrue(notes.waitForExistence(timeout: 5))
        let retry = app.buttons["subject-detail-study-material-mutation-retry"]
        bringIntoView(retry, in: app)
        retry.tap()
        XCTAssertTrue(retry.waitForNonExistence(timeout: 5))
        notes.buttons["Cancel"].tap()

        let summary = app.descendants(matching: .any)["review-user-synonyms"]
        bringIntoView(summary, in: app, scrollDown: true)
        XCTAssertTrue(summary.label.contains("Private room"))
        XCTAssertTrue(open.isEnabled)
        XCTAssertFalse(input.exists)
    }

    func test_savedWork_opensFromHistoryWithCompactToolbar_atLargerText() {
        let app = launchReview(appearance: .dark, extraArguments: [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"
        ])
        defer { app.terminate() }
        app.tabBars.buttons["Reviews"].tap()
        XCTAssertTrue(app.textFields["review-answer-field"].waitForExistence(timeout: 5))
        let toolbar = app.navigationBars.firstMatch
        XCTAssertTrue(toolbar.buttons["review-wrap-up-button"].exists)
        XCTAssertFalse(toolbar.buttons["review-saved-work-button"].exists)
        toolbar.buttons["review-last-answers-button"].tap()
        let savedWork = app.buttons["review-saved-work-button"]
        XCTAssertTrue(savedWork.waitForExistence(timeout: 5))
        savedWork.tap()
        XCTAssertTrue(app.staticTexts["No archived review work."].waitForExistence(timeout: 5))
        app.navigationBars["Saved Work"].buttons["Done"].tap()
        app.buttons["review-history-done"].tap()
        XCTAssertTrue(app.textFields["review-answer-field"].waitForExistence(timeout: 5))
        XCTAssertTrue(toolbar.buttons["review-wrap-up-button"].exists)
        XCTAssertTrue(toolbar.buttons["review-last-answers-button"].exists)
    }

    func test_reviewDetailsUseOneHeadingPerFamily_inLightAndDarkLargerText() {
        for appearance in [UITestAppearance.light, .dark] {
            let app = launchReview(appearance: appearance, extraArguments: [
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"
            ])
            let submitted = enterIncorrectFeedback(in: app)
            openReviewDetails(in: app)
            let otherFamily = submitted.isMeaning ? "review-reading-details" : "review-meaning-details"
            let other = disclosure(otherFamily, in: app)
            bringIntoView(other, in: app)
            other.tap()
            let readingMnemonic = app.descendants(matching: .any)
                .matching(identifier: "review-reading-mnemonic").firstMatch
            bringIntoView(readingMnemonic, in: app)
            XCTAssertTrue(readingMnemonic.exists)
            XCTAssertTrue(app.descendants(matching: .any)
                .matching(identifier: "review-meaning-mnemonic").firstMatch.exists)
            XCTAssertFalse(app.staticTexts["Readings"].exists, "A Reading disclosure already names this content.")
            XCTAssertFalse(app.staticTexts["Reading Mnemonic"].exists)
            XCTAssertFalse(app.staticTexts["Meaning Mnemonic"].exists)
            let checkpoint = XCTAttachment(screenshot: app.screenshot())
            checkpoint.name = "Study headings - \(appearance) - larger text"
            checkpoint.lifetime = .keepAlways
            add(checkpoint)
            let undo = app.buttons["review-undo-button"]
            bringIntoView(undo, in: app, scrollDown: true)
            undo.tap()
            XCTAssertTrue(app.textFields["review-answer-field"].waitForExistence(timeout: 5))
            app.terminate()
        }
    }

    func test_frozenSaveRecoveryPersistsAtAccessibilitySize_withoutAudit() {
        executionTimeAllowance = 240
        let app = launchReview(appearance: .dark, extraArguments: ["-FixtureSubjectStudyMaterialOfflineOnce",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        defer { app.terminate() }
        let (draftNote, retry) = prepareFrozenRecovery(in: app)
        let note = app.textViews["subject-detail-meaning-note-editor"]
        assertFrozenPayload(in: app, note: draftNote) { bringIntoView($0, in: app) }
        retry.tap()
        waitForEnabled(app.buttons["subject-detail-save-study-material-button"])
        XCTAssertFalse(retry.exists)
        bringIntoView(note, in: app, scrollDown: true)
        XCTAssertEqual(note.value as? String, draftNote)
        app.navigationBars["Notes"].buttons["Cancel"].tap()
        let kanji = app.buttons["review-related-subject-302"]
        bringIntoView(kanji, in: app, scrollDown: true)
        kanji.tap()
        let vocabulary = app.buttons["subject-detail-amalgamations-301"]
        bringIntoView(vocabulary, in: app)
        vocabulary.tap()
        assertDefinition(app, contains: "Vocabulary")
        let edit = app.buttons["subject-detail-study-material-button"]
        bringIntoView(edit, in: app)
        edit.tap()
        bringIntoView(note, in: app, scrollDown: true)
        XCTAssertEqual(note.value as? String, draftNote.trimmingCharacters(in: .whitespacesAndNewlines))
        let reading = app.textViews["subject-detail-reading-note-editor"]
        bringIntoView(reading, in: app)
        XCTAssertEqual(reading.value as? String, "Say へや aloud.")
        XCTAssertFalse(synonymInput(in: app).exists)
        app.navigationBars["Notes"].buttons["Cancel"].tap()
        let synonyms = app.descendants(matching: .any)["subject-detail-user-synonyms"]
        bringIntoView(synonyms, in: app, scrollDown: true)
        XCTAssertEqual(synonyms.label, "Chamber")
    }

    func test_frozenSaveRecoveryAuditAtStandardSize() throws {
        try exerciseFrozenRecoveryAudit(category: "UICTContentSizeCategoryL", appearance: .light)
    }

    func test_frozenSaveRecoveryPreservesDraftAtAccessibilitySize() throws {
        try exerciseFrozenRecoveryAudit(category: "UICTContentSizeCategoryAccessibilityXXXL")
    }

    private func exerciseRelatedDefinitions(appearance: UITestAppearance) throws {
        executionTimeAllowance = 240
        let app = launchReview(appearance: appearance)
        defer { app.terminate() }
        let submitted = enterIncorrectFeedback(in: app)
        let field = app.textFields["review-answer-field"]
        let result = app.staticTexts["review-answer-result"]
        let feedback = result.value as? String
        let counts = questionCountLabel(in: app)
        let undo = app.buttons["review-undo-button"]
        XCTAssertTrue(undo.exists)
        openReviewDetails(in: app)
        let reviewTile = app.buttons["review-related-subject-302"]
        bringIntoView(reviewTile, in: app)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Compact related cards - \(appearance)"
        screenshot.lifetime = .keepAlways
        add(screenshot)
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
        XCTAssertTrue((result.value as? String ?? "").contains(submitted.answer))
        XCTAssertEqual(questionCountLabel(in: app), counts)
        XCTAssertTrue(undo.exists)
        bringIntoView(undo, in: app, scrollDown: true)
        undo.tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        let restoredInput = field.value as? String ?? ""
        XCTAssertEqual(restoredInput == field.placeholderValue ? "" : restoredInput, "")
        XCTAssertEqual(questionCountLabel(in: app), submitted.originalCount)
        XCTAssertTrue(app.staticTexts[submitted.isMeaning ? "Vocabulary Meaning" : "Vocabulary Reading"].exists)
        XCTAssertFalse(app.staticTexts["review-answer-result"].exists)
    }

    private func assertNativeFixtureLaunch(_ app: XCUIApplication) {
        // NativeRootView has no legacy fixture-isolation-status badge. The
        // inherited setup denies runner traffic; Scripts/test.sh inspects the
        // app-process violation marker for this exact shared run ID afterward.
        let environment = ProcessInfo.processInfo.environment
        let runID = [environment["WANIKANI_UI_TEST_RUN_ID"], environment["IOS_UI_TEST_RUN_ID"]]
            .compactMap { $0 }
            .first { !$0.isEmpty && !$0.hasPrefix("$(") }
            ?? "local-\(ProcessInfo.processInfo.processIdentifier)"
        XCTAssertEqual(app.launchEnvironment["WANIKANI_UI_TEST_RUN_ID"], runID)
        XCTAssertEqual(app.launchEnvironment["WANIKANI_UI_TESTING"], "1")
        XCTAssertEqual(app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"], "1")
        for flag in ["-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
                     "-FixtureReviewSubjectNavigation", "-FixtureResetPersistentState"] {
            XCTAssertTrue(app.launchArguments.contains(flag), flag)
        }
        let scenarioIndex = app.launchArguments.firstIndex(of: "-UITestScenario")
        XCTAssertEqual(scenarioIndex.map { app.launchArguments[$0 + 1] }, "reviewVocabulary")
    }

    private func enterIncorrectFeedback(
        in app: XCUIApplication
    ) -> SubmittedFeedback {
        app.tabBars.buttons["Reviews"].tap()
        let field = app.textFields["review-answer-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        let placeholder = field.placeholderValue ?? ""
        XCTAssertTrue(["Enter meaning", "Enter reading"].contains(placeholder), placeholder)
        let isMeaning = placeholder == "Enter meaning"
        let originalCount = questionCountLabel(in: app)
        field.tap()
        // Enter romaji through the reading field and assert the converted kana.
        field.typeText(isMeaning ? "unrelated" : "hoka")
        let answer = isMeaning ? "unrelated" : "ほか"
        XCTAssertEqual(field.value as? String, answer)
        let submit = app.buttons["review-submit-button"]
        XCTAssertTrue(submit.waitForExistence(timeout: 5))
        waitForEnabled(submit)
        XCTAssertTrue(submit.isHittable)
        submit.tap()
        let result = app.staticTexts["review-answer-result"]
        XCTAssertTrue(result.waitForExistence(timeout: 5), "Details exists only after grading reaches feedback.")
        XCTAssertEqual(result.label, "Incorrect")
        XCTAssertEqual(result.value as? String, "Your answer: \(answer)")
        XCTAssertFalse(field.exists)
        return SubmittedFeedback(isMeaning: isMeaning, answer: answer, originalCount: originalCount)
    }

    private func disclosure(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        // Identifiers are attached to DisclosureGroup label text; its exposed
        // element type is not guaranteed to be Button at every text size.
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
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
        let open = app.buttons["subject-detail-open-synonym"]
        bringIntoView(open, in: app)
        open.tap()
        let synonym = synonymInput(in: app)
        bringIntoView(synonym, in: app)
        synonym.tap()
        synonym.typeText("Private room\n")
        let summary = app.descendants(matching: .any)["subject-detail-user-synonyms"]
        let saved = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS %@", "Private room"), object: summary
        )
        XCTAssertEqual(XCTWaiter.wait(for: [saved], timeout: 5), .completed)
        pop(app)
        assertDefinition(app, contains: "Kanji")
        vocabulary.tap()
        assertDefinition(app, contains: "Vocabulary")
        assertReopenedMaterial(in: app)
        pop(app)
        assertDefinition(app, contains: "Kanji")
    }

    private func assertReopenedMaterial(in app: XCUIApplication) {
        let synonyms = app.descendants(matching: .any)["subject-detail-user-synonyms"]
        bringIntoView(synonyms, in: app)
        XCTAssertTrue(synonyms.label.contains("Private room"))
        let edit = app.buttons["subject-detail-study-material-button"]
        bringIntoView(edit, in: app)
        edit.tap()
        let note = app.textViews["subject-detail-meaning-note-editor"]
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        XCTAssertEqual(note.value as? String, "Picture a familiar room.")
        XCTAssertEqual(app.textViews["subject-detail-reading-note-editor"].value as? String, "Say へや aloud.")
        app.navigationBars["Notes"].buttons["Cancel"].tap()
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
        for _ in 0..<18 {
            if element.exists && element.isHittable { return }
            let scroll = app.scrollViews.allElementsBoundByIndex.first(where: \.isHittable)
            let frame = scroll?.frame ?? app.frame
            let top = max(frame.minY, app.navigationBars.firstMatch.frame.maxY)
            let keyboard = app.keyboards.firstMatch
            let tabBar = app.tabBars.firstMatch
            let bottom = min(
                frame.maxY, keyboard.exists ? keyboard.frame.minY : frame.maxY,
                tabBar.exists ? tabBar.frame.minY : frame.maxY
            )
            guard bottom > top else { break }
            let target = element.exists ? element.frame : .zero
            let moveDown = target.isEmpty ? scrollDown : target.maxY <= top || (scrollDown && target.minY < top)
            let start = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
                dx: min(frame.maxX - 10, app.frame.maxX - 10), dy: (top + bottom) / 2
            ))
            let distance = (bottom - top) * 0.4
            start.press(
                forDuration: 0.05,
                thenDragTo: start.withOffset(CGVector(dx: 0, dy: moveDown ? distance : -distance)),
                withVelocity: .slow, thenHoldForDuration: 0.1
            )
        }
        XCTAssertTrue(element.exists && element.isHittable, "Expected visible control: \(element)")
    }
}

private extension ReviewSubjectNavigationUITests {
    func exerciseFrozenRecoveryAudit(category: String, appearance: UITestAppearance = .dark) throws {
        executionTimeAllowance = 240
        let app = launchReview(appearance: appearance, extraArguments: ["-FixtureSubjectStudyMaterialOfflineOnce",
            "-UIPreferredContentSizeCategoryName", category])
        defer { app.terminate() }
        let (draftNote, retry) = prepareFrozenRecovery(in: app)
        let note = app.textViews["subject-detail-meaning-note-editor"]
        if category == "UICTContentSizeCategoryL" {
            assertCancelPromptKeepsFrozenChange(in: app) { bringIntoView($0, in: app) }
        }
        revealFrozenPayloadForAudit(in: app)
        try auditFrozenSaveRecovery(in: app, expectedNote: draftNote)
        restoreFormViewportAfterAudit(in: app)
        bringIntoView(retry, in: app)
        retry.tap()
        let finished = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: retry)
        XCTAssertEqual(XCTWaiter.wait(for: [finished], timeout: 5), .completed)
        bringIntoView(note, in: app, scrollDown: true)
        XCTAssertEqual(note.value as? String, draftNote)
        XCTAssertTrue(app.navigationBars["Notes"].exists)
    }

    func auditFrozenSaveRecovery(in app: XCUIApplication, expectedNote: String) throws {
        let originalContinueAfterFailure = continueAfterFailure
        continueAfterFailure = true
        defer { continueAfterFailure = originalContinueAfterFailure }
        // Keep evidence even if XCTest records a failure before invoking the handler.
        attachRecoveryAuditCheckpoint(in: app, expectedNote: expectedNote)
        let observer = RecoveryAuditIssueObserver(testCase: self)
        XCTestObservationCenter.shared.addTestObserver(observer)
        defer {
            XCTestObservationCenter.shared.removeTestObserver(observer)
            observer.attachRecordedIssues()
        }
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .textClipped, .trait]) { issue in
            let detail = "\(issue.detailedDescription)\n\(issue.element?.debugDescription ?? "No element supplied")"
            print("Study material accessibility audit: \(detail)")
            self.keepAuditAttachment(XCTAttachment(string: detail), named: "frozen-save-audit-issue")
            observer.captureAuditMetadata(issue)
            // False records the issue as a test failure; no audit issue is waived.
            return false
        }
    }
    func attachRecoveryAuditCheckpoint(in app: XCUIApplication, expectedNote: String) {
        let buttonIdentifiers = [
            "subject-detail-study-material-mutation-retry",
            "subject-detail-save-study-material-button"
        ]
        let identifiers = [
            "subject-detail-saved-change-meaning-note",
            "subject-detail-saved-change-reading-note",
            "subject-detail-saved-change-synonyms",
            "subject-detail-meaning-note-editor"
        ]
        let controls = buttonIdentifiers.map { identifier in
            auditElementState(app.buttons[identifier], named: identifier)
        } + identifiers.map { identifier in
            auditElementState(
                app.descendants(matching: .any).matching(identifier: identifier).firstMatch, named: identifier
            )
        }
        let state = ([
            "Checkpoint: test_frozenSaveRecoveryPreservesDraftAtAccessibilitySize, immediately before audit",
            "Expected draft note: \(String(reflecting: expectedNote))",
            "Expected saved note: \(String(reflecting: expectedNote.trimmingCharacters(in: .whitespacesAndNewlines)))",
            "Application frame: \(app.frame)",
            auditElementState(app.navigationBars["Notes"], named: "Notes navigation bar"),
            auditElementState(app.keyboards.firstMatch, named: "Keyboard"),
            auditElementState(app.scrollViews.firstMatch, named: "First scroll view"),
            auditElementState(app.collectionViews.firstMatch, named: "First collection view")
        ] + controls).joined(separator: "\n")
        keepAuditAttachment(XCTAttachment(string: state), named: "frozen-save-before-audit-state")
        keepAuditAttachment(XCTAttachment(string: app.debugDescription), named: "frozen-save-before-audit-full-AX")
        keepAuditAttachment(XCTAttachment(screenshot: app.screenshot()), named: "frozen-save-before-audit-screen")
    }
    func openReviewDetails(in app: XCUIApplication) {
        let details = disclosure("review-item-info-button", in: app)
        XCTAssertTrue(details.waitForExistence(timeout: 5))
        bringIntoView(details, in: app)
        details.tap()
    }
    func launchReview(
        appearance: UITestAppearance, extraArguments: [String] = []
    ) -> XCUIApplication {
        let app = UITestApplicationFactory.make(
            authenticated: true, scenario: "reviewVocabulary", appearance: appearance
        )
        app.launchArguments += [
            "-FixtureAccount", "-FixtureAccountAuthenticated",
            "-FixtureReviewSubjectNavigation", "-FixtureResetPersistentState"
        ]
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launchArguments += extraArguments
        assertNativeFixtureLaunch(app)
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Reviews"].waitForExistence(timeout: 5))
        return app
    }
    func prepareFrozenRecovery(in app: XCUIApplication) -> (String, XCUIElement) {
        _ = enterIncorrectFeedback(in: app)
        openReviewDetails(in: app)
        let edit = app.buttons["review-edit-notes"]
        bringIntoView(edit, in: app)
        edit.tap()
        let note = app.textViews["subject-detail-meaning-note-editor"]
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        note.tap()
        note.typeText(" Unsaved note")
        let draftNote = note.value as? String ?? ""
        app.buttons["subject-detail-save-study-material-button"].tap()
        let retry = app.buttons["subject-detail-study-material-mutation-retry"]
        let savedNote = app.descendants(matching: .any)["subject-detail-saved-change-meaning-note"]
        bringIntoView(savedNote, in: app)
        let savedText = savedNote.label + " " + (savedNote.value as? String ?? "")
        XCTAssertTrue(savedText.contains(draftNote.trimmingCharacters(in: .whitespacesAndNewlines)))
        return (draftNote, retry)
    }
}
