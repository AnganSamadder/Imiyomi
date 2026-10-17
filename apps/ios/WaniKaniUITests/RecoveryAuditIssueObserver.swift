import XCTest

// Observe only the recovery audit, before xcresult serialization can omit the
// original associated error. Observation never replaces or handles an issue.
final class RecoveryAuditIssueObserver: NSObject, XCTestObservation {
    private weak var observedTestCase: XCTestCase?
    private let lock = NSLock()
    private var recordedIssues: [[String: Any]] = []

    init(testCase: XCTestCase) {
        observedTestCase = testCase
        super.init()
    }

    func testCase(_ testCase: XCTestCase, didRecord issue: XCTIssue) {
        guard testCase === observedTestCase else { return }
        let payload: [String: Any] = [
            "testCase": testCase.name,
            "timestamp": Date().timeIntervalSince1970,
            "issueTypeRawValue": issue.type.rawValue,
            "compactDescription": issue.compactDescription,
            "detailedDescription": Self.jsonValue(issue.detailedDescription),
            "associatedError": Self.jsonValue(issue.associatedError.map { $0 as NSError }),
            "attachments": issue.attachments.map { attachment in
                ["name": Self.jsonValue(attachment.name),
                 "uniformTypeIdentifier": attachment.uniformTypeIdentifier,
                 "userInfo": Self.jsonValue(attachment.userInfo)]
            }
        ]
        lock.lock()
        recordedIssues.append(payload)
        lock.unlock()
    }

    func attachRecordedIssues() {
        lock.lock()
        let payloads = recordedIssues
        recordedIssues.removeAll()
        lock.unlock()
        guard let testCase = observedTestCase else { return }
        for payload in payloads {
            attach(payload, named: "frozen-save-recorded-issue.json", to: testCase)
        }
    }

    func captureAuditMetadata(_ issue: XCUIAccessibilityAuditIssue) {
        guard let testCase = observedTestCase else { return }
        attach([
            "testCase": testCase.name,
            "timestamp": Date().timeIntervalSince1970,
            "auditTypeRawValue": issue.auditType.rawValue,
            "compactDescription": issue.compactDescription,
            "hasElement": issue.element != nil
        ], named: "frozen-save-audit-metadata.json", to: testCase)
    }

    private func attach(_ payload: [String: Any], named name: String, to testCase: XCTestCase) {
        let attachment: XCTAttachment
        do {
            let data = try JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys])
            attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
        } catch {
            attachment = XCTAttachment(string: "Could not export public issue metadata: \(error)")
        }
        attachment.name = name
        attachment.lifetime = .keepAlways
        testCase.add(attachment)
    }

    private static func jsonValue(_ optionalValue: Any?, depth: Int = 0) -> Any {
        guard let value = optionalValue else { return NSNull() }
        guard depth < 8 else { return ["depthLimit": depth, "type": String(reflecting: type(of: value))] }
        switch value {
        case is NSNull, is String, is NSNumber:
            return value
        case let error as NSError:
            return ["domain": error.domain, "code": error.code,
                    "userInfo": jsonValue(error.userInfo, depth: depth + 1)]
        case let dictionary as [String: Any]:
            return dictionary.mapValues { jsonValue($0, depth: depth + 1) }
        case let array as [Any]:
            return array.map { jsonValue($0, depth: depth + 1) }
        case let data as Data:
            return ["dataBase64": data.base64EncodedString()]
        default:
            return ["type": String(reflecting: type(of: value)), "description": String(describing: value)]
        }
    }
}

extension ReviewSubjectNavigationUITests {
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
