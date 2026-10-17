import XCTest

extension ReviewSubjectNavigationUITests {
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
