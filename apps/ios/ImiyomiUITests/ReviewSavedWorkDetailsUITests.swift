import XCTest

extension OfflineReferenceUITests {
    /// All three fixtures use the same radical. Only the detail screen should expose the typed answer.
    func inspectSavedSpeech(in app: XCUIApplication, link: String, title: String) throws {
        let open = app.buttons[link]
        reveal(open, in: app)
        let answer = app.staticTexts["review-saved-local-answer"]
        let draft = app.staticTexts["review-archived-draft"]
        let list = app.descendants(matching: .any)["review-saved-work-list"].firstMatch
        XCTAssertTrue(list.exists)
        let exposed = list.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Speech"))
        XCTAssertFalse(exposed.firstMatch.exists)
        XCTAssertFalse(answer.exists)
        XCTAssertFalse(draft.exists)
        XCTAssertFalse(list.buttons["Check Status"].exists)
        XCTAssertFalse(list.staticTexts["Synced to WaniKani"].exists)
        try app.performAccessibilityAudit(for: [.contrast, .textClipped])
        open.tap()

        let detail = app.navigationBars[title]
        XCTAssertTrue(detail.waitForExistence(timeout: 5))
        let content = app.descendants(matching: .any)["review-saved-work-detail"].firstMatch
        let savedAnswer = content.staticTexts["review-saved-local-answer"]
        reveal(savedAnswer, in: app)
        XCTAssertTrue(savedAnswer.label.contains("Speech"))
        XCTAssertFalse(content.staticTexts["review-archived-draft"].exists,
                       "A graded answer must not appear a second time as a possible draft")
        XCTAssertFalse(content.textFields.firstMatch.exists)
        XCTAssertFalse(content.textViews.firstMatch.exists)
        XCTAssertFalse(content.buttons.firstMatch.exists)

        // XCTest can still see the active review behind the two sheets.
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        for control in [app.textFields["review-answer-field"], app.buttons["review-submit-button"],
                        app.buttons["review-retry-save-button"], app.buttons["Check Status"]] where control.exists {
            XCTAssertFalse(control.isHittable, "A covered review control is reachable in Saved Work")
        }

        try app.performAccessibilityAudit(for: [.contrast, .textClipped])
        detail.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Saved Work"].waitForExistence(timeout: 5))
        XCTAssertTrue(open.waitForExistence(timeout: 5))
        XCTAssertFalse(exposed.firstMatch.exists)
        XCTAssertFalse(answer.exists)
        XCTAssertFalse(draft.exists)
    }
}
