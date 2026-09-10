import XCTest

@MainActor
final class AccountAuditComparisonUITests: FixtureUITestCase {
    // Diagnostic only. Both controls require externally verified maximum system text size.
    func testTokenSectionFullAuditAtExternalMaximumWithLaunchOverride() throws {
        try auditTokenSectionAtExternalMaximum(presentationArguments: [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ])
    }

    func testTokenSectionFullAuditAtExternalMaximum() throws {
        try auditTokenSectionAtExternalMaximum(presentationArguments: [])
    }

    private func auditTokenSectionAtExternalMaximum(presentationArguments: [String]) throws {
        let app = launchFixture("connected", presentationArguments: presentationArguments)
        XCTAssertEqual(
            app.launchArguments.contains("-UIPreferredContentSizeCategoryName"),
            presentationArguments.contains("-UIPreferredContentSizeCategoryName")
        )
        openAccount(app, requiresVisibleTokenField: false)
        let token = app.secureTextFields["wanikani-api-token-field"]
        for _ in 0..<8 {
            if token.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(token.isHittable, "Token entry must remain reachable at maximum text size.")
        let initialScreen = XCTAttachment(screenshot: app.screenshot())
        initialScreen.name = "Externally configured maximum before full audit"
        initialScreen.lifetime = .keepAlways
        add(initialScreen)
        try app.performAccessibilityAudit()
    }

}
