import XCTest

extension OfflineReferenceUITests {
    /// All three fixtures use the same radical. Only the detail screen should expose the typed answer.
    func inspectSavedSpeech(in app: XCUIApplication, link: String, title: String) {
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
        XCTAssertFalse(app.buttons["Check Status"].exists)
        XCTAssertFalse(app.staticTexts["Synced to WaniKani"].exists)
        open.tap()

        let detail = app.navigationBars[title]
        XCTAssertTrue(detail.waitForExistence(timeout: 5))
        reveal(answer, in: app)
        XCTAssertTrue(answer.label.contains("Speech"))
        XCTAssertFalse(app.textFields["review-answer-field"].exists)
        XCTAssertFalse(app.buttons["review-submit-button"].exists)
        XCTAssertFalse(app.buttons["review-retry-save-button"].exists)
        XCTAssertFalse(app.buttons["Check Status"].exists)

        detail.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Saved Work"].waitForExistence(timeout: 5))
        XCTAssertTrue(open.waitForExistence(timeout: 5))
        XCTAssertFalse(exposed.firstMatch.exists)
        XCTAssertFalse(answer.exists)
        XCTAssertFalse(draft.exists)
    }
}
