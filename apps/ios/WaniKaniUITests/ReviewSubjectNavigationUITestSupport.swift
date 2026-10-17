import XCTest

extension ReviewSubjectNavigationUITests {
    func revealFrozenPayloadForAudit(in app: XCUIApplication) {
        let payload = app.staticTexts["subject-detail-saved-change-meaning-note"]
        let retry = app.buttons["subject-detail-study-material-mutation-retry"]
        let form = app.collectionViews.firstMatch
        for attempt in 0...8 {
            let top = app.navigationBars["Study Material"].frame.maxY
            let bottom = min(form.frame.maxY, retry.frame.minY - 16)
            let availableHeight = bottom - top
            guard availableHeight > 0 else { break }
            let target = payload.exists ? payload.frame : .zero
            if !target.isEmpty, target.minY >= top, target.maxY <= bottom, payload.isHittable { return }
            guard attempt < 8 else { break }
            let maximumDrag = availableHeight * 0.45
            let displacement = target.isEmpty ? -maximumDrag :
                min(maximumDrag, max(-maximumDrag, (top + bottom) / 2 - target.midY))
            let start = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
                dx: app.frame.maxX - 10, dy: (top + bottom) / 2
            ))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: displacement)),
                        withVelocity: .slow, thenHoldForDuration: 0.1)
        }
        XCTFail("Frozen meaning payload must be fully visible above the pinned recovery controls before auditing.")
    }

    func assertFrozenPayload(in app: XCUIApplication, note: String, makeVisible: (XCUIElement) -> Void) {
        let expected = [
            ("meaning-note", "Meaning Note, \(note.trimmingCharacters(in: .whitespacesAndNewlines))"),
            ("reading-note", "Reading Note, Say へや aloud."),
            ("synonyms", "Synonyms, Chamber")
        ]
        for (suffix, label) in expected {
            let row = app.staticTexts["subject-detail-saved-change-\(suffix)"]
            makeVisible(row)
            XCTAssertEqual(row.label, label)
        }
    }

    func assertCancelPromptKeepsFrozenChange(
        in app: XCUIApplication, makeVisible: (XCUIElement) -> Void
    ) {
        let cancel = app.buttons["subject-detail-study-material-mutation-cancel"]
        makeVisible(cancel)
        cancel.tap()
        let popover = app.popovers.firstMatch
        let keep = app.buttons["Keep Change"]
        if popover.waitForExistence(timeout: 2) {
            XCTAssertTrue(popover.buttons["Cancel Change"].exists)
            keepAuditAttachment(XCTAttachment(screenshot: app.screenshot()), named: "frozen-save-cancel-popover")
            let dismiss = app.otherElements["PopoverDismissRegion"]
            XCTAssertTrue(dismiss.exists && dismiss.isHittable)
            dismiss.tap()
            XCTAssertFalse(popover.exists)
        } else {
            XCTAssertTrue(keep.waitForExistence(timeout: 5))
            keep.tap()
            XCTAssertFalse(keep.exists)
        }
        let retry = app.buttons["subject-detail-study-material-mutation-retry"]
        makeVisible(retry)
        XCTAssertTrue(retry.exists && retry.isHittable)
    }

    func restoreFormViewportAfterAudit(in app: XCUIApplication) {
        let form = app.collectionViews.firstMatch
        XCTAssertTrue(form.exists)
        for _ in 0..<3 {
            if form.cells.count > 0 { break }
            form.swipeDown()
        }
        XCTAssertGreaterThan(form.cells.count, 0, "The audit must leave a recoverable rendered Form.")
        keepAuditAttachment(XCTAttachment(screenshot: app.screenshot()), named: "frozen-save-after-audit-screen")
    }

    func questionCountLabel(in app: XCUIApplication) -> String {
        app.staticTexts.matching(
            NSPredicate(format: "label MATCHES %@", "[0-9]+ questions? left")
        ).firstMatch.label
    }

    func synonymInput(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier == %@ AND (elementType == %d OR elementType == %d)",
            "subject-detail-synonym-field",
            XCUIElement.ElementType.textField.rawValue, XCUIElement.ElementType.textView.rawValue
        )).firstMatch
    }

    func auditElementState(_ element: XCUIElement, named name: String) -> String {
        guard element.exists else { return "\(name): exists=false" }
        return """
        \(name): exists=true, hittable=\(element.isHittable), enabled=\(element.isEnabled), frame=\(element.frame)
          label=\(String(reflecting: element.label)), value=\(String(reflecting: element.value))
        """
    }

    func keepAuditAttachment(_ attachment: XCTAttachment, named name: String) {
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
