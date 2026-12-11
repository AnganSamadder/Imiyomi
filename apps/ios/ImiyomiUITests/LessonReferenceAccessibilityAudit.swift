import XCTest

/// System navigation bars cap some text sizes and provide Large Content Viewer.
/// The native Done accommodation was exercised at Accessibility XXXL on iOS 26.0.1.
/// Keep every other finding in the full reference audit actionable.
enum LessonReferenceAccessibilityAudit {
    private static let dismissalIdentifier = "lesson-quiz-reference-dismiss"

    private struct Control: Equatable {
        var type: XCUIElement.ElementType = .button
        var identifier = dismissalIdentifier
        var label = "Done"
        var frame: CGRect
        var enabled = true
        var hittable = true
    }

    private struct Navigation {
        var identifier = "Name"
        var frame = CGRect(x: 0, y: 78, width: 402, height: 54)
        var viewport = CGRect(x: 0, y: 0, width: 402, height: 874)
        var barMatches = 1
        var controlMatches = 1
    }

    private static func accepts(
        type: XCUIAccessibilityAuditType, reported: Control?, owned: Control?, navigation: Navigation
    ) -> Bool {
        guard type == .dynamicType, let reported, let owned,
              navigation.barMatches == 1, navigation.controlMatches == 1,
              ["Name", "Meaning", "Reading"].contains(navigation.identifier),
              reported == owned, reported.type == .button,
              reported.identifier == dismissalIdentifier, reported.label == "Done",
              reported.enabled, reported.hittable,
              [reported.frame, navigation.frame, navigation.viewport].allSatisfy(validRectangle),
              navigation.viewport.contains(navigation.frame),
              navigation.frame.contains(reported.frame) else { return false }
        return true
    }

    private static func validRectangle(_ frame: CGRect) -> Bool {
        !frame.isNull && !frame.isInfinite && frame.size.width > 0 && frame.size.height > 0 &&
            [frame.origin.x, frame.origin.y, frame.size.width, frame.size.height].allSatisfy { $0.isFinite }
    }

    @MainActor
    private static func accepts(_ issue: XCUIAccessibilityAuditIssue, in app: XCUIApplication) -> Bool {
        guard issue.auditType == .dynamicType, let element = issue.element, element.exists else { return false }
        let bars = app.navigationBars.containing(.button, identifier: dismissalIdentifier)
        guard bars.count == 1 else { return false }
        let bar = bars.element
        let controls = bar.buttons.matching(identifier: dismissalIdentifier)
        guard controls.count == 1 else { return false }
        func record(_ element: XCUIElement) -> Control {
            Control(type: element.elementType, identifier: element.identifier, label: element.label,
                    frame: element.frame, enabled: element.isEnabled, hittable: element.isHittable)
        }
        return accepts(
            type: issue.auditType, reported: record(element), owned: record(controls.element),
            navigation: Navigation(identifier: bar.identifier, frame: bar.frame, viewport: app.frame,
                                   barMatches: bars.count, controlMatches: controls.count)
        )
    }

    @MainActor
    static func perform(in app: XCUIApplication, test: XCTestCase) throws {
        let previousFailurePolicy = test.continueAfterFailure
        test.continueAfterFailure = true
        let observer = RecoveryAuditIssueObserver(testCase: test)
        XCTestObservationCenter.shared.addTestObserver(observer)
        defer {
            XCTestObservationCenter.shared.removeTestObserver(observer)
            observer.attachRecordedIssues()
            test.continueAfterFailure = previousFailurePolicy
        }
        try app.performAccessibilityAudit { issue in
            observer.captureAuditMetadata(issue)
            let detail = "Type: \(issue.auditType.rawValue)\n\(issue.detailedDescription)\n"
                + (issue.element?.debugDescription ?? "No element supplied")
            let attachment = XCTAttachment(string: detail)
            attachment.name = "lesson-reference-accessibility-issue"
            attachment.lifetime = .keepAlways
            test.add(attachment)
            guard accepts(issue, in: app) else { return false }
            let reason = XCTAttachment(string:
                "Accepted native navigation-bar text-size constraint for the identified Done control. "
                + "Large Content Viewer and dismissal were verified at Accessibility XXXL on iOS 26.0.1. "
                + "See docs/acceptance/app-appearance-2026-11-05. Recheck this accommodation if the control changes."
            )
            reason.name = "lesson-reference-native-bar-accommodation"
            reason.lifetime = .keepAlways
            test.add(reason)
            return true
        }
    }

    static func assertClassifierBoundaries() {
        let button = Control(frame: CGRect(x: 325, y: 82, width: 57, height: 36))
        let navigation = Navigation()
        XCTAssertTrue(accepts(type: .dynamicType, reported: button, owned: button, navigation: navigation))
        XCTAssertFalse(accepts(type: .dynamicType, reported: nil, owned: button, navigation: navigation))
        XCTAssertFalse(accepts(type: .dynamicType, reported: button, owned: nil, navigation: navigation))
        for type: XCUIAccessibilityAuditType in [.contrast, .elementDetection, [.dynamicType, .contrast], .all] {
            XCTAssertFalse(accepts(type: type, reported: button, owned: button, navigation: navigation))
        }
        assertInvalidControls(button, navigation: navigation)
        assertInvalidNavigation(navigation, button: button)
    }

    private static func assertInvalidControls(_ button: Control, navigation: Navigation) {
        func changed(_ mutation: (inout Control) -> Void) -> Control {
            var copy = button
            mutation(&copy)
            return copy
        }
        let invalid: [Control] = [
            changed { $0.type = .staticText }, changed { $0.identifier = "other-dismissal" },
            changed { $0.label = "Close" }, changed { $0.enabled = false }, changed { $0.hittable = false },
            changed { $0.frame = .zero }, changed { $0.frame = .null }, changed { $0.frame = .infinite },
            changed { $0.frame = CGRect(x: 325, y: 82, width: -1, height: 36) },
            changed { $0.frame = CGRect(x: 325, y: 82, width: 57, height: 100) },
            changed { $0.frame = CGRect(x: 325, y: 700, width: 57, height: 36) }
        ]
        for control in invalid {
            XCTAssertFalse(accepts(type: .dynamicType, reported: control, owned: control, navigation: navigation))
        }
        let shifted = changed { $0.frame = $0.frame.offsetBy(dx: 1, dy: 0) }
        XCTAssertFalse(accepts(type: .dynamicType, reported: shifted, owned: button, navigation: navigation))
    }

    private static func assertInvalidNavigation(_ navigation: Navigation, button: Control) {
        func changed(_ mutation: (inout Navigation) -> Void) -> Navigation {
            var copy = navigation
            mutation(&copy)
            return copy
        }
        let invalid: [Navigation] = [
            changed { $0.identifier = "Other" }, changed { $0.barMatches = 0 }, changed { $0.barMatches = 2 },
            changed { $0.controlMatches = 0 }, changed { $0.controlMatches = 2 },
            changed { $0.frame = .zero }, changed { $0.frame = .infinite },
            changed { $0.viewport = .zero }, changed { $0.viewport = .infinite },
            changed { $0.viewport = CGRect(x: 0, y: 400, width: 402, height: 400) }
        ]
        for context in invalid {
            XCTAssertFalse(accepts(type: .dynamicType, reported: button, owned: button, navigation: context))
        }
    }
}
