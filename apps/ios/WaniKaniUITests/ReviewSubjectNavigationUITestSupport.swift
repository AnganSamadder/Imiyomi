import XCTest

extension ReviewSubjectNavigationUITests {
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
